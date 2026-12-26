import XCTest

/// Телефон и часы вместе. Вторая половина — WatchTests/AuditPairWatch.swift; шаги сверяются через файлы /tmp/pair_N.
@MainActor final class AuditPair: XCTestCase {
    let h = Audit()
    func say(_ n: Int, _ t: String) { try? t.write(toFile: "/tmp/pair_\(n)", atomically: true, encoding: .utf8) }
    func hear(_ n: Int, _ s: Int = 90) -> String { for _ in 0..<s { if let t = try? String(contentsOfFile: "/tmp/pair_\(n)", encoding: .utf8) { return t }; sleep(1) }; return "нет ответа" }
    func reps(_ a: XCUIApplication) -> String { let r = a.descendants(matching: .any)["reps"].firstMatch; return r.exists ? r.label : "-" }
    func testPhone() {
        continueAfterFailure = true
        let a = h.enter(); h.card(a, reset: true); h.begin(a); sleep(6)
        let s1 = a.staticTexts["step"].label; say(1, "\(s1)|\(reps(a))")
        let w2 = hear(2); sleep(3); h.note("9-часы → телефон: «сделал»", a.staticTexts["status"].exists && a.staticTexts["status"].label.contains("ОТДЫХ") || h.screenText(a).contains("ОТДЫХ"), "часы: \(w2); телефон: \(a.staticTexts["status"].exists ? a.staticTexts["status"].label : "-") \(h.screenText(a).suffix(150))")
        if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(2); for _ in 0..<3 where a.buttons["reps-plus"].exists { a.buttons["reps-plus"].tap() }; sleep(4); say(3, "\(a.staticTexts["step"].label)|\(reps(a))")
        let w4 = hear(4); sleep(3); h.note("9-пауза с часов", a.buttons["resume"].exists, "часы: \(w4); на телефоне пауза=\(a.buttons["resume"].exists)")
        if a.buttons["resume"].exists { a.buttons["resume"].tap() }; sleep(2); a.buttons["edit-plan"].tap(); sleep(2); if a.buttons["pe-swap-next"].exists { a.buttons["pe-swap-next"].tap() }; sleep(4); say(5, a.staticTexts["step"].label)
        let w6 = hear(6, 120); sleep(6); let d = a.buttons["done"]; h.note("Д6-итог на телефоне после «Завершить» на часах", d.exists, "часы: \(w6); итог на телефоне=\(d.exists)")
        if d.exists { h.reveal(a, d); d.tap() }; sleep(5); say(7, "готово на телефоне"); let w8 = hear(8); h.note("Д6-«Готово» закрывает оба", w8.contains("закрыт"), w8)
    }

    func testPhoneFormats() {
        continueAfterFailure = true
        for (i, f) in ["Круговая", "Подходы", "На максимум", "На время", "AMRAP", "EMOM", "Табата"].enumerated() {
            let a = h.relaunch(); h.card(a); h.pick(a, format: f); h.begin(a); sleep(4); say(20 + i, f); _ = hear(40 + i, 60); h.quit(a)
        }
        let a = h.relaunch(); h.card(a); h.pick(a, format: "Круговая"); a.buttons["card-close"].tap()
    }
}
