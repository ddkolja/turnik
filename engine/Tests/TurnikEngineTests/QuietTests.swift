import Testing
import Foundation
@testable import TurnikEngine

@Suite("Тишина на тренировке: когда запускать команду")
struct QuietTests {
    let w = UUID(), other = UUID()

    @Test("включаем один раз за тренировку")
    func on() {
        #expect(quietAction(enabled: true, active: true, workout: w, attempted: nil, isOn: false) == .on)
        #expect(quietAction(enabled: true, active: true, workout: w, attempted: w, isOn: false) == nil)   // уже пробовали
        #expect(quietAction(enabled: true, active: true, workout: w, attempted: other, isOn: false) == .on)
        #expect(quietAction(enabled: false, active: true, workout: w, attempted: nil, isOn: false) == nil)
    }

    @Test("выключаем после тренировки, даже если настройку успели снять; не включали — не трогаем")
    func off() {
        #expect(quietAction(enabled: true, active: false, workout: w, attempted: w, isOn: true) == .off)
        #expect(quietAction(enabled: false, active: false, workout: nil, attempted: nil, isOn: true) == .off)
        #expect(quietAction(enabled: true, active: false, workout: w, attempted: w, isOn: false) == nil)
    }

    @Test("адрес запуска команды: русское имя и пробелы закодированы, есть возврат в приложение")
    func url() throws {
        let u = try #require(shortcutURL(name: "Turnik тишина & сон", callback: "turnik2"))
        let c = try #require(URLComponents(url: u, resolvingAgainstBaseURL: false))
        #expect(c.scheme == "shortcuts" && c.host == "x-callback-url" && c.path == "/run-shortcut")
        let q = Dictionary(uniqueKeysWithValues: (c.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(q["name"] == "Turnik тишина & сон")
        #expect(q["x-success"] == "turnik2://quiet/ok")
        #expect(q["x-error"] == "turnik2://quiet/error")
        #expect(q["x-cancel"] == "turnik2://quiet/error")
    }
}
