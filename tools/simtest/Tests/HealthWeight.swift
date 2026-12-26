import XCTest

/// Пункт 5: вес, записанный в «Здоровье», приходит в профиль сам, без нажатия.
extension Audit {
    private func press1(_ h: XCUIApplication, _ p: String, _ name: String) -> Bool {
        let e = h.descendants(matching: .any).matching(NSPredicate(format: p)).allElementsBoundByIndex.last { $0.frame.width > 0 && $0.isHittable }
        guard let e else { dump(h, "health_\(name)"); note("Здоровье: \(name)", nil, "не найдено"); return false }; e.tap(); sleep(2); return true
    }
    private func addWeight(_ kg: String) -> Bool {
        let h = XCUIApplication(bundleIdentifier: "com.apple.Health"); h.terminate(); h.activate(); sleep(4)
        for _ in 0..<4 { let c = h.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'ContinueButton' OR label IN {'Продолжить','Далее','Не сейчас'}")).firstMatch; guard c.exists, c.isHittable else { break }; c.tap(); sleep(2) }
        h.terminate(); h.activate(); sleep(3)   // после приветствия поверх остаётся экран профиля
        let t = h.buttons["UIA.Health.Tab.Browse"]; guard t.waitForExistence(timeout: 8) else { return false }; t.tap(); sleep(2)
        guard press1(h, "label BEGINSWITH 'Показатели тела' OR label BEGINSWITH 'Измерения тела'", "Показатели тела") else { return false }
        let w = h.descendants(matching: .any).matching(NSPredicate(format: "label == 'Вес'")).firstMatch; for _ in 0..<4 where !(w.exists && w.isHittable) { h.swipeUp() }
        guard press1(h, "label == 'Вес' OR label BEGINSWITH 'Вес,'", "Вес"), press1(h, "label IN {'Добавить данные','Добавить'}", "Добавить данные") else { return false }
        dump(h, "health_add"); let f = h.textFields.allElementsBoundByIndex.last; f?.tap(); (f ?? h).typeText(kg); return press1(h, "label IN {'Добавить','Готово'} AND elementType == 9", "сохранить")
    }
    func testH1Weight() {
        continueAfterFailure = true
        guard addWeight("83") else { return }
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); let r = a.buttons["integration-scales"]; reveal(a, r); r.tap(); sleep(4)
        for id in ["com.apple.HealthPrivacyService", "com.apple.springboard"] { let s = XCUIApplication(bundleIdentifier: id); let on = s.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'AllCategoryButton' OR label IN {'Включить все','Turn On All'}")).firstMatch; if on.exists { on.tap(); sleep(1); let ok = s.buttons.matching(NSPredicate(format: "label IN {'Разрешить','Allow'}")).firstMatch; if ok.exists { ok.tap(); sleep(3) } } }
        let al = any(a, "UIA.Health.Allow.Button"); if al.waitForExistence(timeout: 3) { al.tap(); sleep(3) }
        // iOS 27: второй шаг — за какой срок делиться; «Разрешить» оживает после выбора.
        let ok = a.buttons["Разрешить"].firstMatch
        if ok.waitForExistence(timeout: 3) { for y in [0.52, 0.56, 0.60, 0.64] where !ok.isEnabled { a.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: y)).tap(); sleep(1) }; dump(a, "weight0"); if ok.isEnabled { ok.tap(); sleep(5) } }
        dump(a, "weight1"); note("Вес: после доступа", texts(a).contains("83"), String(texts(a).suffix(200)))
        XCUIDevice.shared.press(.home); guard addWeight("82") else { return }
        a.activate(); sleep(6); a.buttons["tab-progress"].tap(); sleep(4); let w = any(a, "weight-latest"); reveal(a, w); note("Вес пришёл сам", w.label.contains("82"), w.label)
    }
}
