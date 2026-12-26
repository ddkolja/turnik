import Testing
import Foundation
@testable import TurnikEngine

private func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("journal-\(UUID()).jsonl") }
private func ev(_ seq: Int, _ k: EventKind) -> Event { Event(id: UUID(), seq: seq, at: Date(timeIntervalSince1970: 1000 + Double(seq)), kind: k) }

@Suite("Локальный журнал событий")
struct JournalTests {
    @Test("записанное переживает перезапуск")
    func survivesRestart() throws {
        let u = tmp(); defer { try? FileManager.default.removeItem(at: u) }
        let a = try Journal(url: u)
        try a.append(ev(1, .started)); try a.append(ev(2, .stepCompleted(reps: 7))); try a.append(ev(3, .discarded))
        let b = try Journal(url: u)
        #expect(b.events.map(\.kind) == [.started, .stepCompleted(reps: 7), .discarded])
        #expect(b.lastSeq == 3)
    }
    @Test("повтор события с тем же id не дублируется")
    func idempotent() throws {
        let u = tmp(); defer { try? FileManager.default.removeItem(at: u) }
        let j = try Journal(url: u); let e = ev(1, .started)
        #expect(try j.append(e) == true)
        #expect(try j.append(e) == false)
        #expect(try Journal(url: u).events.count == 1)
    }
    @Test("событие после начала: следующий номер и «после N» для соседа")
    func afterSeq() throws {
        let u = tmp(); defer { try? FileManager.default.removeItem(at: u) }
        let j = try Journal(url: u)
        try j.append(ev(1, .started)); try j.append(ev(2, .paused)); try j.append(ev(3, .resumed))
        #expect(j.nextSeq == 4)
        #expect(j.events(after: 1).map(\.seq) == [2, 3])
    }
    @Test("оборванная последняя строка (падение при записи) не ломает чтение")
    func tornTail() throws {
        let u = tmp(); defer { try? FileManager.default.removeItem(at: u) }
        let j = try Journal(url: u); try j.append(ev(1, .started))
        let h = try FileHandle(forWritingTo: u); try h.seekToEnd(); try h.write(contentsOf: Data("{\"id\":\"oops".utf8)); try h.close()
        let r = try Journal(url: u)
        #expect(r.events.count == 1)
        try r.append(ev(2, .paused))
        #expect(try Journal(url: u).events.count == 2)
    }
    @Test("файл журнала не открыть — работа в памяти, без падения")
    func unwritableFallsBackToMemory() throws {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID())/sub/journal.jsonl")
        #expect(throws: (any Error).self) { try Journal(url: u) }
        let j = Journal.open(url: u)
        #expect(j.persistent == false)
        #expect(try j.append(ev(1, .started)) == true)
        #expect(try j.append(ev(2, .paused)) == true)
        #expect(j.events.map(\.kind) == [.started, .paused])
        #expect(!FileManager.default.fileExists(atPath: u.path))
    }
    @Test("файл открывается — open пишет на диск")
    func openPersists() throws {
        let u = tmp(); defer { try? FileManager.default.removeItem(at: u) }
        let j = Journal.open(url: u)
        #expect(j.persistent == true)
        try j.append(ev(1, .started))
        #expect(try Journal(url: u).events.count == 1)
    }
    @Test("журнал + reduce восстанавливают состояние")
    func restores() throws {
        let u = tmp(); defer { try? FileManager.default.removeItem(at: u) }
        let j = try Journal(url: u)
        try j.append(ev(1, .started)); try j.append(ev(2, .paused))
        let st = reduce(plan: [PlanStep(id: "a", name: "a", type: .time, duration: 30, phase: .main)],
                        events: try Journal(url: u).events, now: Date(timeIntervalSince1970: 2000))
        #expect(st.status == .paused)
    }
}

@Suite("Журнал: текущая тренировка")
struct JournalCurrentTests {
    @Test("последняя начатая — по времени, события чужих тренировок не попадают, перезапуск даёт то же")
    func current() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("c-\(UUID()).jsonl")
        defer { try? FileManager.default.removeItem(at: url) }
        let j = try Journal(url: url), a = UUID(), b = UUID(), t = Date(timeIntervalSince1970: 4_200_000)
        #expect(j.current == nil)
        try j.append(Event(id: UUID(), seq: 5, at: t.addingTimeInterval(100), kind: .started, workout: b))
        try j.append(Event(id: UUID(), seq: 1, at: t, kind: .started, workout: a))          // старое пришло позже
        try j.append(Event(id: UUID(), seq: 2, at: t.addingTimeInterval(1), kind: .paused, workout: a))
        try j.append(Event(id: UUID(), seq: 6, at: t.addingTimeInterval(101), kind: .paused, workout: b))
        #expect(j.current?.workout == b && j.current?.events.map(\.seq) == [5, 6])
        #expect(try Journal(url: url).current?.events.map(\.seq) == [5, 6])
    }
}
