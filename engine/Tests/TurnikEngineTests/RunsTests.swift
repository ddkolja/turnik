import Testing
@testable import TurnikEngine

@Suite("Лесенки одной строкой") struct RunsTests {
    @Test("соседние одинаковые вместе, через другое упражнение — отдельно, порядок цел") func runs() {
        let r = consecutiveRuns(["a1", "a2", "b1", "a3", "a4", "a5"]) { $0.first }
        #expect(r == [["a1", "a2"], ["b1"], ["a3", "a4", "a5"]])
        #expect(consecutiveRuns([Int]()) { $0 }.isEmpty)
    }
}
