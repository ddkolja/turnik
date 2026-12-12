import Testing
import Foundation
@testable import TurnikEngine

private let t0 = Date(timeIntervalSince1970: 5_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let start = [Event(id: UUID(), seq: 1, at: at(0), kind: .started)]
private func timed(_ id: String, sec: Int) -> PlanItem {
    PlanItem(id: id, durationSec: sec, restSec: 10, sets: 1,
             exercise: ExerciseSpec(id: id, nameRu: id.uppercased(), exerciseType: "TIME"))
}

@Suite("Варианты на те же мышцы (P-230)")
struct VariantTests {
    private let knees = ExerciseSpec(id: "knees", nameRu: "Колени", exerciseType: "TIME", defaultDurationSec: 99)

    @Test("меняется только движение: время и отдых остаются, во всех оставшихся кругах")
    func keepsTiming() {
        let p = buildPlan(PlanInput(main: [timed("run", sec: 40), timed("b", sec: 20)], cycles: 2, cycleRestSec: 60))
        let s = reduce(plan: p, events: start + [ev(2, .planEdited(.variant(exerciseId: "run", phase: .main, with: knees)), 16)], now: at(16))
        let hit = s.plan.filter { $0.exerciseId == "knees" }
        #expect(hit.count == 2); #expect(hit.allSatisfy { $0.duration == 40 && $0.name == "Колени" })
        #expect(!s.plan.contains { $0.exerciseId == "run" })
        #expect(s.plan.map(\.restSec) == p.map(\.restSec))
    }

    @Test("уже сделанные круги не переписываются")
    func doneStays() {
        let p = buildPlan(PlanInput(main: [timed("run", sec: 40), timed("b", sec: 20)], cycles: 2, cycleRestSec: 60))
        let e = start + [ev(2, .stepCompleted(reps: 0), 20), ev(3, .phaseSkipped, 21), ev(4, .stepCompleted(reps: 0), 30), ev(5, .phaseSkipped, 31),
                         ev(6, .planEdited(.variant(exerciseId: "run", phase: .main, with: knees)), 32)]
        let s = reduce(plan: p, events: e, now: at(33))
        #expect(s.plan.first?.exerciseId == "run")
        #expect(s.plan.filter { $0.exerciseId == "knees" }.count == 1)
    }
}

@Suite("Три статуса часов (P-352)")
struct WatchStatusTests {
    private let now = at(1000)
    private func st(installed: Bool = true, reachable: Bool = true, session: Bool? = true, age: Double? = 3) -> WatchStatus {
        WatchStatus(appInstalled: installed, reachable: reachable, session: session, lastSample: age.map { now.addingTimeInterval(-$0) }, now: now)
    }
    @Test("всё хорошо") func ok() { #expect(st() == WatchStatus(link: .on, session: .on, pulse: .on)) }
    @Test("связь есть, сеанса и пульса нет — не «подключено»") func partial() {
        #expect(st(session: false, age: nil) == WatchStatus(link: .on, session: .off, pulse: .wait))
        #expect(st(session: nil).session == .wait)
    }
    @Test("нет приложения — связь off; не на связи — wait") func link() {
        #expect(st(installed: false, reachable: false).link == .off)
        #expect(st(reachable: false).link == .wait)
    }
    @Test("замер старше минуты — не пульс") func stale() { #expect(st(age: 61).pulse == .wait); #expect(st(age: 59).pulse == .on) }
}
