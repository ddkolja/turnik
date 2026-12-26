import XCTest

/// Кнопки часов, которых не касался ни один прогон: профиль, звук, карточка, программы, практики, лента.
@MainActor
final class AuditWatch2: XCTestCase {
    func note(_ id: String, _ ok: Bool?, _ t: String) { print("AUDIT|\(id)|\(ok == nil ? "не проверено" : ok! ? "работает" : "сломано")|\(t)") }
    func open(_ section: Int) -> XCUIApplication {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launchArguments = ["-section", "\(section)"]; a.launch(); sleep(4); return a
    }
    func save(_ a: XCUIApplication, _ n: String) { try? a.debugDescription.write(toFile: "/tmp/audit_w_\(n).txt", atomically: true, encoding: .utf8) }
    func show(_ a: XCUIApplication, _ e: XCUIElement) -> Bool {   // короткими шагами: обычное смахивание пролетает мимо
        for _ in 0..<22 { if e.exists, e.isHittable, e.frame.midY > 40, e.frame.midY < a.frame.height - 25 { return true }
            a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.72)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.4))); usleep(500_000) }
        return e.exists && e.isHittable
    }
    func flip(_ a: XCUIApplication, _ l: String) {
        let s = a.switches.matching(NSPredicate(format: "label == %@ OR identifier == %@", l, l)).firstMatch
        guard show(a, s) else { note("часы-\(l)", nil, "не найден"); return }
        let b = "\(s.value ?? "")"; s.tap(); sleep(1); let c = "\(s.value ?? "")"; s.tap(); sleep(1); note("часы-\(l)", b != c, "\(b) → \(c) → \(s.value ?? "")")
    }
    func testProfileSound() {
        continueAfterFailure = true
        let a = open(5); save(a, "profile"); 
        func week() -> XCUIElement { a.cells.matching(NSPredicate(format: "label BEGINSWITH 'В неделю'")).firstMatch }
        if show(a, week()) { let b = week().label; week().buttons["minus"].tap(); sleep(2); let m = week().label; week().buttons["plus"].tap(); sleep(2); note("часы-В неделю", m != b && week().label == b, "\(b) → \(m) → \(week().label)") } else { save(a, "profile2"); note("часы-В неделю", nil, "не найден") }
        flip(a, "watch-art")
        let q = a.buttons["Тишина на тренировке"]; if q.exists || show(a, q) { q.tap(); sleep(1); note("часы-Тишина", a.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Фокусирование'")).firstMatch.exists, "объяснение открылось") }
        let b = open(5); let z = b.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Звук'")).firstMatch; guard show(b, z) else { note("часы-Звук", nil, "не найден"); return }
        z.tap(); sleep(1); save(b, "sound"); note("часы-Звук", b.switches.count > 0, "переключателей \(b.switches.count)"); for l in ["Звук в тренировке", "Сигналы отсчёта", "Вибрация"] { flip(b, l) }
        let t = b.buttons["snd-test"]; if show(b, t) { t.tap(); sleep(1); note("часы-snd-test", b.staticTexts["snd-status"].exists, b.staticTexts["snd-status"].exists ? b.staticTexts["snd-status"].label : "ответа нет") }
    }
    func testCard2() {
        continueAfterFailure = true
        let a = open(0); save(a, "library"); let r = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")).firstMatch; guard show(a, r) else { save(a, "library2"); note("часы-каталог", nil, "строк нет"); return }
        r.tap(); sleep(3); for _ in 0..<2 { a.swipeUp(); sleep(1) }; save(a, "card"); flip(a, "watch-warm"); flip(a, "watch-cool")
        let f = a.buttons["watch-fav"]; if show(a, f) { let b = f.label; f.tap(); sleep(2); note("часы-watch-fav", f.label != b, "\(b) → \(f.label)"); f.tap(); sleep(1) }
    }
    func testOther() { continueAfterFailure = true; for (n, s) in [(1, "exercises"), (2, "diary"), (3, "feed"), (4, "progress")] { let a = open(n); save(a, s); note("часы-раздел \(s)", !a.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'не удалось' OR label CONTAINS[c] 'error'")).firstMatch.exists, a.staticTexts.allElementsBoundByIndex.prefix(6).map(\.label).joined(separator: " · ")) } }
}
