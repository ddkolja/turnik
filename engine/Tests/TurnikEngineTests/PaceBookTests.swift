import Testing
import Foundation
@testable import TurnikEngine

// Темп на устройстве: пишется локально сразу, на сервер уходит когда есть сеть, сервер и устройство сливаются без потерь.

@Suite("Книга темпа на устройстве")
struct PaceBookTests {
    private func lp(_ r: Double, _ n: Int) -> LearnedPace { LearnedPace(secPerRep: r, samples: n) }

    @Test("после занятия записанное остаётся локально и помечено к отправке")
    func recordMarksDirty() {
        var b = PaceBook()
        b.record(["a": lp(2, 1)])
        #expect(b.entries["a"] == lp(2, 1))
        #expect(b.unsent == ["a": lp(2, 1)])
    }

    @Test("то, что не изменилось, к отправке заново не ставится")
    func unchangedNotDirty() {
        var b = PaceBook()
        b.record(["a": lp(2, 1)]); b.markSent(["a": lp(2, 1)])
        b.record(["a": lp(2, 1), "b": lp(3, 1)])      // «a» пришло из движка без изменений
        #expect(b.unsent == ["b": lp(3, 1)])
    }

    @Test("отправлено — очередь пуста; изменилось за время отправки — остаётся")
    func markSent() {
        var b = PaceBook()
        b.record(["a": lp(2, 1)])
        let sent = b.unsent
        b.record(["a": lp(2.2, 2)])                    // пока шла отправка, был ещё подход
        b.markSent(sent)
        #expect(b.unsent == ["a": lp(2.2, 2)])
        b.markSent(b.unsent)
        #expect(b.unsent.isEmpty)
    }

    @Test("с сервера берём то, чего у нас нет или что у нас не менялось; неотправленное не затираем")
    func mergeServer() {
        var b = PaceBook()
        b.record(["mine": lp(2, 3)])
        b.merge(server: ["mine": lp(9, 7), "other": lp(4, 5)])
        #expect(b.entries["mine"] == lp(2, 3))          // свежее с устройства главнее
        #expect(b.entries["other"] == lp(4, 5))         // новое с сервера (например, с другого телефона)
        #expect(b.unsent == ["mine": lp(2, 3)])
        b.markSent(b.unsent)
        b.merge(server: ["mine": lp(2, 3), "other": lp(4.5, 6)])
        #expect(b.entries["other"] == lp(4.5, 6))       // отправленное и чужое обновляется с сервера
    }

    @Test("работает без сети: запись и чтение не требуют сервера, формат сохраняется в файл и читается обратно")
    func roundTrip() throws {
        var b = PaceBook()
        b.record(["a": lp(2, 1)])
        let data = try JSONEncoder().encode(b)
        let back = try JSONDecoder().decode(PaceBook.self, from: data)
        #expect(back == b)
        #expect(back.unsent == ["a": lp(2, 1)])
    }

    @Test("в движок отдаётся то, что есть на устройстве")
    func feedsEngine() {
        var b = PaceBook()
        b.record(["a": lp(2, 4)])
        var o = RunOptions(adaptiveTime: true); b.apply(to: &o)
        #expect(o.pace.learned["a"] == lp(2, 4))
    }
}
