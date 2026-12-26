import Testing
import Foundation
@testable import TurnikEngine

// T-52, правило владельца от 14.12.2026: на повторы — одно упражнение и одно подтверждение;
// на время — два этапа с настраиваемым отдыхом; в разминке и заминке отдыха нет.

private let t0 = Date(timeIntervalSince1970: 4_000_000)
private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }
private func ev(_ seq: Int, _ k: EventKind, _ s: Double) -> Event { Event(id: UUID(), seq: seq, at: at(s), kind: k) }
private let start = [Event(id: UUID(), seq: 1, at: at(0), kind: .started)]

private func item(_ id: String, type: String = "REPS", per: Bool = false, mode: String? = nil, reps: Int = 10, rest: Int = 20) -> PlanItem {
    PlanItem(id: id, reps: reps, durationSec: 30, restSec: rest, restFixed: true,
             exercise: ExerciseSpec(id: id, nameRu: id.uppercased(), exerciseType: type, defaultReps: reps,
                                    defaultDurationSec: 30, perSide: per, sideMode: mode))
}
private func input(_ main: [PlanItem], sideRest: Int? = nil, warm: [PlanItem] = [], cool: [PlanItem] = [], cycles: Int = 1) -> PlanInput {
    var p = PlanInput(main: main, cycles: cycles, cycleRestSec: 90, warmupItems: warm, cooldownItems: cool)
    p.sideRestSec = sideRest
    return p
}

@Suite("T-52: две стороны на повторы — одно упражнение")
struct TwoSidesRepsTests {
    @Test("один шаг без стороны, повторы — на каждую сторону", arguments: ["EACH", "ALTERNATE", nil] as [String?])
    func oneStep(mode: String?) {
        let plan = buildPlan(input([item("a", per: true, mode: mode)]))
        #expect(plan.count == 1)
        #expect(plan[0].side == nil && plan[0].perSide)
        #expect(plan[0].reps == 10 && plan[0].totalReps == 20)
        #expect(plan[0].restSec == 0)
    }

    @Test("в разминке и заминке — тоже один шаг")
    func warmupAndCooldown() {
        let plan = buildPlan(input([item("m")], warm: [item("w", per: true, mode: "EACH")], cool: [item("c", per: true, mode: "EACH")]))
        #expect(plan.map(\.exerciseId) == ["w", "m", "c"])
    }

    @Test("одно подтверждение: в итоге оба плеча одной записью")
    func oneConfirmation() {
        let plan = buildPlan(input([item("a", per: true, mode: "EACH"), item("b")]))
        let s = reduce(plan: plan, events: start + [ev(2, .stepCompleted(reps: 12), 20)], now: at(20))
        #expect(s.results.count == 1)
        #expect(s.results[0].reps == 12 && s.results[0].totalReps == 24)
        #expect(s.summary.main.map(\.reps) == [24])
    }

    @Test("слева 12, справа 9: в итоге 21, другие записи не тронуты")
    func unequalSides() {
        let plan = buildPlan(input([item("a", per: true, mode: "EACH"), item("b")]))
        let evs = start + [ev(2, .stepCompleted(reps: 12), 20), ev(3, .sideRepsSet(index: 0, left: 12, right: 9), 20)]
        let s = reduce(plan: plan, events: evs, now: at(21))
        #expect(s.results[0].reps == 12 && s.results[0].right == 9 && s.results[0].totalReps == 21)
        #expect(s.summary.main.map(\.reps) == [21])
        // Поправили общее число — стороны снова поровну.
        let e = reduce(plan: plan, events: evs + [ev(4, .resultEdited(index: 0, reps: 8), 22)], now: at(23))
        #expect(e.results[0].right == nil && e.results[0].totalReps == 16)
    }

    @Test("вернулись назад: разница сторон видна и правится; у обычного упражнения её нет")
    func unequalSidesRevisit() {
        let plan = buildPlan(input([item("a", per: true, mode: "EACH"), item("b")]))
        let evs = start + [ev(2, .stepCompleted(reps: 12), 20), ev(3, .sideRepsSet(index: 0, left: 12, right: 9), 20), ev(4, .stepBack, 25)]
        #expect(reduce(plan: plan, events: evs, now: at(26)).revisit?.totalReps == 21)
        let s = reduce(plan: plan, events: evs + [ev(5, .sideRepsSet(index: 0, left: 11, right: 10), 27)], now: at(28))
        #expect(s.revisit?.reps == 11 && s.revisit?.right == 10)
        let single = buildPlan(input([item("b"), item("c")]))
        let o = reduce(plan: single, events: start + [ev(2, .stepCompleted(reps: 12), 20), ev(3, .sideRepsSet(index: 0, left: 5, right: 9), 20)], now: at(21))
        #expect(o.results[0].totalReps == 12)
    }

    @Test("последнее упражнение: уточнение сторон успевает до конца тренировки")
    func unequalSidesLast() {
        let plan = buildPlan(input([item("a", per: true, mode: "EACH")]))
        let s = reduce(plan: plan, events: start + [ev(2, .stepCompleted(reps: 12), 20), ev(3, .sideRepsSet(index: 0, left: 12, right: 9), 20)], now: at(20))
        #expect(s.summary.main.map(\.reps) == [21])
    }

    @Test("журнал на диске хранит обе стороны")
    func unequalSidesJournal() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Journal(url: url).append(ev(1, .sideRepsSet(index: 2, left: 12, right: 9), 0))
        #expect(try Journal(url: url).events.map(\.kind) == [.sideRepsSet(index: 2, left: 12, right: 9)])
    }

    @Test("расчётное время покрывает обе стороны")
    func timeCoversBothSides() {
        let one = buildPlan(input([item("a")])), two = buildPlan(input([item("a", per: true, mode: "EACH")]))
        let tl1 = Timeline(plan: one, options: RunOptions()), tl2 = Timeline(plan: two, options: RunOptions())
        let lead = Timeline.leadInSeconds   // подход к снаряду один на оба захода
        #expect(tl2.calculatedSeconds(two[0]) - lead == 2 * (tl1.calculatedSeconds(one[0]) - lead))
    }

    @Test("«Дальше»: всего и по сторонам")
    func upcoming() {
        let plan = buildPlan(input([item("a", per: true, mode: "EACH")]))
        #expect(upcomingLabels(plan, from: 0).map(\.count) == ["20 · 10/10"])
    }
}

@Suite("T-52: две стороны на время — два этапа с отдыхом")
struct TwoSidesTimeTests {
    private let plank = item("p", type: "TIME", per: true, rest: 45)

    @Test("левая, отдых между сторонами, правая, отдых упражнения")
    func stages() {
        let plan = buildPlan(input([plank, item("b")], sideRest: 10))
        #expect(plan.map(\.side) == [.left, .right, nil])
        #expect(plan.map(\.restSec) == [10, 45, 0])
    }

    @Test("без настройки отдыха между сторонами нет")
    func noRestByDefault() {
        #expect(buildPlan(input([plank, item("b")])).map(\.restSec) == [0, 45, 0])
    }

    @Test("после левой идёт отдых, потом правая")
    func restPlays() {
        let plan = buildPlan(input([plank, item("b")], sideRest: 10))
        // 10 с заставки, 30 с левая — дальше отдых 10 с
        let s = reduce(plan: plan, events: start, now: at(45))
        #expect(s.phase == .rest && s.stepIndex == 0)
        #expect(reduce(plan: plan, events: start, now: at(51)).stepIndex == 1)
    }

    @Test("общий отдых «у всех» отдых между сторонами не трогает")
    func globalRestKeepsSideRest() {
        let plan = buildPlan(input([plank, item("b")], sideRest: 10))
        #expect(applyRestOverride(plan, 60).map(\.restSec) == [10, 60, 0])
        let s = reduce(plan: plan, events: start + [ev(2, .planEdited(.globalRest(60)), 12), ev(3, .stepCompleted(reps: 0), 20)], now: at(20))
        #expect(s.phase == .rest && s.phaseRemaining == 10)
    }

    @Test("отдых упражнения не заменяет отдых между сторонами")
    func exerciseRestKeepsSideRest() {
        let plan = buildPlan(input([plank, item("b")], sideRest: 10))
        let s = reduce(plan: plan, events: start + [ev(2, .planEdited(.setRest(exerciseId: "p", phase: .main, seconds: 60)), 12)], now: at(12))
        #expect(s.plan.map(\.restSec) == [10, 60, 0])
    }

    @Test("замена на двухстороннее по времени сохраняет отдых между сторонами")
    func replaceKeepsSideRest() {
        let plan = buildPlan(input([item("a"), item("b")], sideRest: 10))
        let spec = ExerciseSpec(id: "x", nameRu: "X", exerciseType: "TIME", defaultDurationSec: 20, perSide: true)
        let s = reduce(plan: plan, events: start + [ev(2, .planEdited(.replace(exerciseId: "a", phase: .main, with: spec)), 12)], now: at(12))
        #expect(s.plan.map(\.side) == [.left, .right, nil])
        #expect(s.plan[0].restSec == 10)
    }

    @Test("в разминке и заминке отдыха нет: ни между сторонами, ни выставленного руками")
    func noRestOutsideMain() {
        let plan = buildPlan(input([item("m")], sideRest: 10, warm: [plank], cool: [item("c", type: "TIME", per: true)]))
        #expect(plan.filter { $0.phase != .main }.allSatisfy { $0.restSec == 0 })
        let s = reduce(plan: plan, events: start + [ev(2, .planEdited(.setRest(exerciseId: "p", phase: .warmup, seconds: 60)), 1),
                                                    ev(3, .phaseSkipped, 2), ev(4, .stepCompleted(reps: 0), 10)], now: at(10))
        #expect(s.phase != .rest && s.stepIndex == 1)
    }
}

@Suite("T-52: настройка отдыха между сторонами в записи плана")
struct SideRestSettingTests {
    @Test("попадает в план, который уходит и на часы")
    func written() throws {
        let data = try JSONEncoder().encode(input([item("p", type: "TIME", per: true)]))
        let got = try JSONDecoder().decode(PlanInput.self, from: withSideRest(data, 15))
        #expect(got.sideRestSec == 15)
        #expect(buildPlan(got).map(\.restSec) == [15, 0])
        #expect(withSideRest(data, 15) == withSideRest(data, 15))   // тот же план повторно не считается новым
    }

    @Test("без настройки запись плана не меняется; выставленный ноль снимает прежнее значение")
    func zero() throws {
        let data = try JSONEncoder().encode(input([item("a")]))
        #expect(withSideRest(data, 0) == data)
        #expect(try JSONDecoder().decode(PlanInput.self, from: withSideRest(withSideRest(data, 15), 0)).sideRestSec == nil)
    }
}

@Suite("T-47: отметка круга или подхода")
struct RoundMarkTests {
    @Test("круги — номер круга этого шага; на отдыхе берут следующий шаг, поэтому на границе круга не отстаёт")
    func rounds() {
        let plan = buildPlan(input([item("a"), item("b")], cycles: 3))
        #expect(plan[1].roundMark == RoundMark(kind: .round, number: 1, total: 3))
        #expect(plan[2].roundMark == RoundMark(kind: .round, number: 2, total: 3))
    }

    @Test("в формате «Подходы» — подход")
    func sets() {
        var a = item("a"); a.sets = 4
        var p = input([a]); p.format = "SETS_REPS"
        // На повторы отметки нет: там общий объём и «осталось».
        #expect(buildPlan(p).last?.roundMark == nil)
        var t = item("t", type: "TIME"); t.sets = 4
        var q = input([t]); q.format = "SETS_REPS"
        #expect(buildPlan(q).last?.roundMark == RoundMark(kind: .set, number: 4, total: 4))
    }

    @Test("один круг и один подход, разминка — отметки нет")
    func none() {
        let plan = buildPlan(input([item("a")], warm: [item("w")], cycles: 1))
        #expect(plan.allSatisfy { $0.roundMark == nil })
    }
}
