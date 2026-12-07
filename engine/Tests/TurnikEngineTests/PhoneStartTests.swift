import Testing
import Foundation
@testable import TurnikEngine

private let t0 = Date(timeIntervalSince1970: 1_796_600_000)

@Suite("Часы разбужены телефоном")
struct PhoneStartTests {
    @Test("пока тренировка с телефона не доехала, сеанс часов не гасится")
    func holds() {
        let old = UUID()
        let g = PhoneStartGrace(since: t0, before: old)
        #expect(g.holds(current: old, now: t0.addingTimeInterval(30)))
    }

    @Test("доехала новая тренировка — дальше действуют обычные правила")
    func arrived() {
        let g = PhoneStartGrace(since: t0, before: nil)
        #expect(!g.holds(current: UUID(), now: t0.addingTimeInterval(1)))
    }

    @Test("не доехала за две минуты — сеанс не висит вечно")
    func expires() {
        let g = PhoneStartGrace(since: t0, before: nil)
        #expect(!g.holds(current: nil, now: t0.addingTimeInterval(121)))
    }
}
