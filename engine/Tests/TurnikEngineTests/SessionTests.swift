import Testing
import Foundation
@testable import TurnikEngine

private final class Link: Transport, @unchecked Sendable {
    weak var peer: Session?
    var up = true
    var queue: [Message] = []
    func send(_ m: Message) { if up { try? peer?.receive(m) } else { queue.append(m) } }
    func flush() { up = true; let q = queue; queue = []; q.forEach { try? peer?.receive($0) } }
}
private final class FakeHealth: HealthControl {
    var alive = true; var saved: Bool?
    var isAlive: Bool { alive }
    func end(save: Bool) { alive = false; saved = save }
}
private func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("s-\(UUID()).jsonl") }
private let plan = [PlanStep(id: "a", name: "a", type: .time, duration: 600, phase: .main)]

private struct Pair {
    let watch: Session, phone: Session, wh = FakeHealth(), ph = FakeHealth()
    let wl = Link(), pl = Link()
    init() throws {
        watch = Session(plan: plan, journal: try Journal(url: tmp()))
        phone = Session(plan: plan, journal: try Journal(url: tmp()))
        watch.transport = wl; phone.transport = pl; wl.peer = phone; pl.peer = watch
        watch.health = wh; phone.health = ph
    }
}

@Suite("Сеанс на двух устройствах (T-01)")
struct SessionTests {
    @Test("старт на часах виден на телефоне")
    func startPropagates() throws {
        let p = try Pair()
        try p.watch.perform(.started)
        #expect(p.phone.state().status == .running)
    }
    @Test("«Выйти без сохранения» на телефоне закрывает часы и их сеанс HealthKit без записи")
    func discardOnPhoneClosesWatch() throws {
        let p = try Pair()
        try p.watch.perform(.started); try p.watch.perform(.paused)
        try p.phone.perform(.discarded)
        #expect(p.watch.state().status == .discarded)
        #expect(p.wh.alive == false && p.wh.saved == false)
    }
    @Test("часы были вне связи: после возвращения связи закрываются сами")
    func discardWhileOffline() throws {
        let p = try Pair()
        try p.watch.perform(.started); try p.watch.perform(.paused)
        p.pl.up = false
        try p.phone.perform(.discarded)
        #expect(p.watch.state().status == .paused)
        p.pl.flush()
        #expect(p.watch.state().status == .discarded)
        #expect(p.wh.alive == false)
    }
    @Test("обмен снимками после потери событий тоже закрывает часы")
    func snapshotOnly() throws {
        let p = try Pair()
        try p.watch.perform(.started)
        p.pl.up = false
        try p.phone.perform(.discarded)
        try p.watch.receive(.snapshot(p.phone.snapshot))
        #expect(p.watch.state().status == .discarded)
    }
    @Test("«Завершить» на часах: итог на обоих, запись в «Здоровье»; «Готово» на телефоне закрывает оба")
    func finishThenDone() throws {
        let p = try Pair()
        try p.watch.perform(.started); try p.watch.perform(.finished)
        #expect(p.phone.state().status == .finished && p.ph.saved == true && p.wh.saved == true)
        try p.phone.perform(.summaryDismissed)
        #expect(p.watch.state().status == .closed)
    }
    @Test("одновременный выход на обоих не плодит событий")
    func noDuplicates() throws {
        let p = try Pair()
        try p.watch.perform(.started)
        try p.phone.perform(.discarded); try p.watch.perform(.discarded)
        #expect(p.watch.journal.events.filter { $0.kind == .discarded }.count == 1)
        #expect(p.phone.journal.events.filter { $0.kind == .discarded }.count == 1)
    }
    @Test("отстающий догоняет журнал соседа")
    func catchesUp() throws {
        let p = try Pair()
        p.wl.up = false
        try p.watch.perform(.started); try p.watch.perform(.paused)
        #expect(p.phone.state().status == .idle)
        try p.phone.receive(.snapshot(p.watch.snapshot))
        p.wl.flush()
        #expect(p.phone.state().status == .paused)
    }
}

@Suite("Несколько тренировок подряд")
struct SequentialTests {
    @Test("выход прошлой тренировки не глушит новую")
    func oldTerminalDoesNotPoisonNew() throws {
        let p = try Pair()
        try p.watch.perform(.started); try p.phone.perform(.discarded)
        #expect(p.watch.state().status == .discarded)
        p.wh.alive = true
        try p.watch.perform(.started); try p.watch.perform(.paused)
        #expect(p.phone.state().status == .paused)
        try p.phone.perform(.discarded)
        #expect(p.watch.state().status == .discarded)
        #expect(p.wh.alive == false)
    }
}

@Suite("Чужой снимок не губит новую тренировку")
struct StaleSnapshotTests {
    private func session() throws -> Session {
        Session(plan: plan, journal: try Journal(url: tmp()))
    }

    @Test("снимок «закрыта» от прежней тренировки часов не завершает идущую на телефоне")
    func oldWorkoutSnapshotIgnored() throws {
        let phone = try session()
        try phone.perform(.started)
        #expect(phone.state().status == .running)
        try phone.receive(.snapshot(Snapshot(status: .closed, lastSeq: 40, workout: UUID())))
        #expect(phone.state().status == .running)
        try phone.receive(.snapshot(Snapshot(status: .discarded, lastSeq: 40, workout: UUID())))
        #expect(phone.state().status == .running)
    }

    @Test("часы старой сборки (снимок без id тренировки), отставшие от нашего старта, тоже не завершают её")
    func legacySnapshotBehindOurStartIgnored() throws {
        let phone = try session()
        try phone.perform(.started)   // seq 1
        try phone.perform(.paused); try phone.perform(.resumed)
        try phone.receive(.snapshot(Snapshot(status: .closed, lastSeq: 0)))
        #expect(phone.state().status == .running)
    }

    @Test("снимок той же тренировки по-прежнему завершает её")
    func sameWorkoutSnapshotStillApplies() throws {
        let phone = try session()
        try phone.perform(.started)
        let w = phone.currentWorkout
        try phone.receive(.snapshot(Snapshot(status: .finished, lastSeq: 9, workout: w)))
        #expect(phone.state().status != .running)
    }

    // Владелец: «в списке добавить продолжить тренировку».
    @Test("законченную раньше срока можно продолжить: время между концом и продолжением не считается, второй конец настоящий")
    func continueFinished() throws {
        let s = try session(); nonisolated(unsafe) var t = Date(timeIntervalSince1970: 1_000_000); s.now = { t }
        try s.perform(.started); t += 30; try s.perform(.finished); try s.perform(.summaryDismissed)
        let before = s.state().activeElapsed
        t += 3600; try s.perform(.reopened)
        #expect(s.state().status == .paused && s.state().activeElapsed == before && s.state().reopened == 1)
        try s.perform(.resumed); t += 10
        #expect(s.state().status == .running && s.state().activeElapsed == before + 10)
        try s.perform(.finished)
        #expect(s.state().status == .finished && s.state().activeElapsed == before + 10)
    }

    @Test("завершили с паузы: время на паузе в длительность не входит, и после продолжения тоже")
    func finishFromPause() throws {
        let s = try session(); nonisolated(unsafe) var t = Date(timeIntervalSince1970: 1_000_000); s.now = { t }
        try s.perform(.started); t += 30; try s.perform(.paused); t += 100; try s.perform(.finished)
        #expect(s.state().activeElapsed == 30 && s.state().summary.duration == 30)
        t += 50; try s.perform(.reopened); try s.perform(.resumed); t += 10; try s.perform(.paused); t += 20; try s.perform(.finished)
        #expect(s.state().summary.duration == 40)
    }

    @Test("часы со старым концом не завершают продолженную; событие продолжения поднимает её и там")
    func continueAcrossDevices() throws {
        let phone = try session(), watch = try session()
        try phone.perform(.started); try phone.perform(.finished)
        try watch.receive(.journal(phone.events)); let old = watch.snapshot
        #expect(old.status == .finished)
        try phone.perform(.reopened); try phone.perform(.resumed)
        try phone.receive(.snapshot(old))
        #expect(phone.state().status == .running)
        try watch.receive(.snapshot(phone.snapshot)); #expect(watch.state().status == .finished)   // одного статуса мало — нужны события
        try watch.receive(.journal(phone.events)); #expect(watch.state().status == .running)
    }

    @Test("продолжение переживает перезапуск")
    func continueInJournalFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let j = try Journal(url: url)
        try j.append(Event(id: UUID(), seq: 1, at: Date(), kind: .reopened, workout: UUID()))
        #expect(try Journal(url: url).events.map(\.kind) == [.reopened])
    }
}
