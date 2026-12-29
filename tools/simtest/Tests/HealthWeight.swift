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
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); let r = a.buttons["integration-scales"]; dump(a, "weight_profile"); reveal(a, r); r.tap(); sleep(4)
        for _ in 0..<3 { allowHealth(a, wait: 20) }   // окон может быть несколько подряд: тренировки, затем вес
        dump(a, "weight1"); note("Вес: после доступа", texts(a).contains("83"), String(texts(a).suffix(200)))
        XCUIDevice.shared.press(.home); guard addWeight("82") else { return }
        a.activate(); sleep(3); for _ in 0..<2 { allowHealth(a, wait: 20) }   // при возвращении «Здоровье» может спросить ещё раз — про остальные данные
        sleep(3); a.buttons["tab-progress"].tap(); sleep(4); let w = any(a, "weight-latest"); let shown = reveal(a, w); dump(a, "weight_progress"); XCTAssertTrue(shown && w.exists, "в «Прогрессе» нет последнего веса"); note("Вес пришёл сам", w.label.contains("82"), w.label)
    }
}
