import XCTest

/// Десятая группа: вес в плеере, жалоба на чужой пост, обновление жестом, строки карточки, выход и удаление учётки.
extension Audit {
    private func pull(_ a: XCUIApplication) { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.85))); sleep(3) }
    private func inAlert(_ a: XCUIApplication, _ t: String) { let b = a.alerts.buttons[t]; if b.waitForExistence(timeout: 3) { b.tap(); sleep(1) } }

    func testE1Weight() {
        continueAfterFailure = true
        let a = enter(); find(a, "Жиронда"); let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label BEGINSWITH 'Жиронда 8×8: руки'")).firstMatch
        guard row.waitForExistence(timeout: 8) else { note("кн-weight", nil, "тренировка с гантелями не найдена"); return }; row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 10); begin(a)
        let w = a.buttons["weight"], add = a.buttons["weight-add"]
        for _ in 0..<6 where !w.exists && !add.exists { if a.buttons["skip"].exists { a.buttons["skip"].tap() } else if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(2) }
        dump(a, "weight_play"); if add.exists { add.tap(); sleep(1); note("кн-weight-add", w.exists, "") }
        if w.exists {
            for id in ["weight-plus", "weight-minus"] { press(a, a.buttons[id], id) }
            w.tap(); sleep(1); let f = a.alerts.textFields.firstMatch; if f.waitForExistence(timeout: 3) { f.tap(); if let v = f.value as? String { f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count)) }; f.typeText("12"); inAlert(a, "Сохранить") }; note("кн-weight", w.label.contains("12"), w.label)
            w.tap(); sleep(1); inAlert(a, "Отмена"); note("кн-weight-Отмена", w.label.contains("12"), w.label)
        } else { note("кн-weight", nil, "не показан: \(screenText(a).prefix(120))") }
        quit(a)
    }
    /// Запускать под второй учёткой: нужен чужой пост.
    func testE2Report() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-feed"].tap(); sleep(3); let before = by(a, "post-menu-").count; pull(a); note("кн-лента: обновить жестом", by(a, "post-menu-").count == before && before > 0, "постов \(before)")
        let n = min(by(a, "post-menu-").count, 6); var done = false
        for i in 0..<n where !done { let m = by(a, "post-menu-").element(boundBy: i); reveal(a, m); m.tap(); sleep(1); let r = a.buttons["Пожаловаться"]
            if r.exists { r.tap(); sleep(2); note("кн-Пожаловаться", a.alerts.firstMatch.exists || a.sheets.firstMatch.exists, a.alerts.firstMatch.label); if a.alerts.buttons.firstMatch.exists { a.alerts.buttons.firstMatch.tap() }; done = true }
            else { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.06)).tap(); sleep(1) } }
        if !done { note("кн-Пожаловаться", nil, "чужих постов среди \(n) нет"); dump(a, "feed_e2") }
        a.buttons["tab-diary"].tap(); sleep(2); pull(a); note("кн-дневник: обновить жестом", a.buttons["tab-diary"].isSelected && !a.alerts.firstMatch.exists, "")
        a.buttons["tab-progress"].tap(); sleep(2); pull(a); note("кн-прогресс: обновить жестом", a.buttons["tab-progress"].isSelected && !a.alerts.firstMatch.exists, "")
    }
    func testE3Rows() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); reveal(a, firstItem(a)); let q = items(a), n = q.count, first = q.firstMatch.label
        let o = a.buttons["card-reorder"]; if o.exists { o.tap(); sleep(1); dump(a, "reorder"); let h = a.images.matching(NSPredicate(format: "identifier CONTAINS 'eorder' OR label CONTAINS 'орядок' OR label CONTAINS 'eorder'")); let g = a.buttons.matching(NSPredicate(format: "label CONTAINS 'орядок' OR label CONTAINS 'eorder'"))
            let k = h.count > 1 ? h : g; if k.count > 1 { k.element(boundBy: 0).press(forDuration: 0.6, thenDragTo: k.element(boundBy: 1)); sleep(2); o.tap(); sleep(1); note("кн-карточка: перетащить строку", items(a).firstMatch.label != first, "\(first.prefix(40)) → \(items(a).firstMatch.label.prefix(40))"); o.tap(); sleep(1) } else { note("кн-карточка: перетащить строку", nil, "ручек \(h.count)/\(g.count)") }
            if o.exists { o.tap(); sleep(1) } } else { note("кн-карточка: перетащить строку", nil, "нет «Порядок»") }
        let r = items(a).firstMatch; reveal(a, r); r.swipeLeft(); sleep(1); let d = a.buttons.matching(NSPredicate(format: "label IN {'Delete','Удалить','Убрать'}")).allElementsBoundByIndex.last { $0.isHittable }
        if let d { d.tap(); sleep(1); note("кн-карточка: смахнуть строку", items(a).count < n, "\(n) → \(items(a).count)") } else { note("кн-карточка: смахнуть строку", nil, "кнопки нет") }
        a.buttons["card-close"].tap(); sleep(1); card(a, reset: true)
    }
    func testE5CalDay() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-progress"].tap(); sleep(3); let q = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cal-day-' AND value CONTAINS 'тренировок'")); let d = q.firstMatch
        guard reveal(a, d) else { note("кн-cal-day", nil, "в этом месяце нет дня с тренировкой"); dump(a, "cal"); return }
        let id = d.identifier; d.tap(); sleep(1); let on = a.buttons[id].isSelected, rows = by(a, "month-row-").count; a.buttons[id].tap(); sleep(1); note("кн-cal-day", on && !a.buttons[id].isSelected && rows > 0, "\(id): строк за день \(rows), повторное нажатие снимает")
    }
    func testE4LogoutCancel() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); let b = a.buttons["profile-logout"]; reveal(a, b); b.tap(); sleep(1)
        let c = label(a, "Отмена"); if c.exists, c.isHittable { c.tap() } else { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.08)).tap() }; sleep(1); note("кн-Выйти: Отмена", a.buttons["tab-profile"].exists, "остался в учётке")
        let x = a.buttons["delete-account"]; reveal(a, x); x.tap(); sleep(1); inAlert(a, "Отмена"); note("кн-Удалить аккаунт: Отмена", a.buttons["tab-profile"].exists, "")
    }
    /// Удаляет учётку: только местный сервер и учётка, созданная для проверки (`QA_DELETE=1`).
    func testE9DeleteAccount() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["QA_DELETE"] == "1")
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); let x = a.buttons["delete-account"]; reveal(a, x); x.tap(); sleep(1); inAlert(a, "Удалить навсегда"); sleep(4); note("кн-Удалить навсегда", !a.buttons["tab-profile"].exists, "показан вход")
    }
}
