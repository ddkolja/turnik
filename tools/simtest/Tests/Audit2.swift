import XCTest

/// Вторая группа аудита: записи, копия, избранное, профиль, свёрнутая тренировка, форматы на экране.
extension Audit {
    func by(_ a: XCUIApplication, _ p: String) -> XCUIElementQuery { a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", p)) }
    func pick(_ a: XCUIApplication, format f: String) {
        if f == "Подходы" { bySets(a); return }
        let rounds = a.buttons["По кругам"].firstMatch; reveal(a, rounds); if rounds.exists, !rounds.isSelected { rounds.tap(); sleep(1) }
        let p = a.buttons["card-format"]; reveal(a, p); p.tap(); let o = a.buttons[f].firstMatch; _ = o.waitForExistence(timeout: 4); sleep(1); o.tap(); sleep(1)
    }
    // А13: «Сделать свою версию» у тренировки «по подходам»
    func test20Copy() {
        let a = enter(); find(a, "Жим"); let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label BEGINSWITH 'Жим,'")).firstMatch
        guard row.waitForExistence(timeout: 8) else { note("А13-копия нажатием", nil, "нет тренировки «Жим»"); return }
        row.tap(); _ = a.buttons["card-more"].waitForExistence(timeout: 10); a.buttons["card-more"].tap(); let c = a.buttons["card-copy"]; _ = c.waitForExistence(timeout: 4); c.tap(); sleep(3)
        let al = a.alerts.firstMatch; let t = al.exists ? al.label + " " + al.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ") : "сообщения нет"
        let made = a.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "(копия)")).firstMatch.waitForExistence(timeout: 8) || a.navigationBars.matching(NSPredicate(format: "identifier CONTAINS %@", "(копия)")).firstMatch.exists
        note("А13-копия нажатием", made, "«Сделать свою версию» у «Жим»: открылась копия=\(made) \(t)")
        if al.exists { al.buttons.firstMatch.tap() }
    }
    // И1: поправил два упражнения, сохранил одно
    func test21SessionEdit() {
        let a = enter(); a.buttons["tab-diary"].tap(); let rows = by(a, "history-open-"); let r = rows.firstMatch
        guard r.waitForExistence(timeout: 8) else { note("И1", nil, "дневник пуст"); return }
        for i in 0..<min(8, rows.count) {   // нужна запись, где есть упражнения
            let x = rows.element(boundBy: i); if !x.isHittable { reveal(a, x) }; x.tap(); sleep(2)
            if !screenText(a).contains("Без упражнений") { break }
            for l in ["session-close", "BackButton"] where a.buttons[l].exists { a.buttons[l].tap(); break }; if a.buttons["session-edit"].exists { a.swipeDown(velocity: .fast) }; sleep(1)
        }
        dump(a, "session"); note("И2-фото", reveal(a, a.buttons["publish-photo"]), "кнопка фото в сделанной тренировке"); for _ in 0..<4 { a.swipeDown() }; note("З6-запись", nil, "экран записи: \(screenText(a).prefix(300))"); let e = a.buttons["session-edit"]; _ = e.waitForExistence(timeout: 5); e.tap()
        let f0 = a.textFields["se-reps-0"], f1 = a.textFields["se-reps-1"]
        guard f0.waitForExistence(timeout: 6) else { note("И1", nil, "нет строк"); return }
        guard reveal(a, f1) else { note("И1-две строки", nil, "в записи одна строка"); return }
        let was1 = f1.value as? String ?? ""; f1.tap(); f1.typeText(" 9"); let typed = f1.value as? String ?? ""
        let s = a.buttons["se-save"]; reveal(a, s); s.tap(); sleep(3)
        let closed = !a.buttons["se-close"].exists; if closed { let e2 = a.buttons["session-edit"]; _ = e2.waitForExistence(timeout: 5); e2.tap(); _ = f0.waitForExistence(timeout: 5); reveal(a, f1) }
        note("И1-две строки", (f1.value as? String ?? "") == typed, "вписал «\(typed)» во вторую (было «\(was1)»), сохранил первую: окно закрылось=\(closed), во второй теперь «\(f1.value as? String ?? "")»")
    }
    // Упражнения: «Комплексы» и избранное
    func test22ComplexesAndFavorites() {
        let a = enter(); a.buttons["tab-exercises"].tap(); let c = a.buttons["ex-complexes"]; _ = c.waitForExistence(timeout: 8); c.tap(); sleep(2)
        let t = screenText(a); note("Комплексы из «Упражнений»", !t.contains("переносятся"), String(t.suffix(200)))
    }
    // Свернул, открыл вторую, вернулся
    func test23OneAtATime() {
        let a = enter(); card(a); begin(a); let s0 = a.staticTexts["step"].label
        a.buttons["pause"].tap(); let m = a.buttons["minimize"]; _ = m.waitForExistence(timeout: 5); reveal(a, m); m.tap()
        let c = a.buttons["continue-workout"]; let ok = c.waitForExistence(timeout: 8)
        note("З2-свернуть", ok, "карточка «Продолжить» в списке"); 
        a.buttons["tab-profile"].tap(); sleep(1); a.buttons["tab-workouts"].tap(); note("З2-профиль и обратно", c.waitForExistence(timeout: 5), "«Продолжить» на месте после профиля")
        find(a, "Неоконченная"); let r = a.buttons["workout-wsu-pat-unfinished"]; if r.waitForExistence(timeout: 8) { r.tap(); let g = a.buttons["card-start"]; _ = g.waitForExistence(timeout: 8); g.tap(); sleep(3)
            let al = a.alerts.firstMatch; note("6-вторая тренировка", al.exists, al.exists ? "\(al.label): \(al.buttons.allElementsBoundByIndex.map(\.label))" : "предупреждения нет; \(screenText(a).prefix(120))")
            if al.exists { al.buttons["Вернуться к ней"].tap(); sleep(3) } }
        let b = a.staticTexts["step"]; note("6-«Вернуться к ней» одним нажатием", b.exists && b.isHittable, "плеер на экране=\(b.exists && b.isHittable)"); if !(b.exists && b.isHittable), c.exists { c.tap(); sleep(1) }
        note("6-возврат", b.exists && b.isHittable && b.label.lowercased() == s0.lowercased(), "было «\(s0)», стало «\(b.exists ? b.label : "нет плеера")»")
        if a.buttons["resume"].exists { a.buttons["resume"].tap() }; quit(a)
    }
    // Ж7/форматы: что видно на первом подходе каждого вида
    func test24Formats() {
        for f in ["На максимум", "На время", "AMRAP", "EMOM", "Табата"] {
            let a = relaunch(); card(a); pick(a, format: f); begin2(a)
            note("Формат \(f)", a.staticTexts["step"].exists, String(screenText(a).suffix(330))); dump(a, "fmt_\(f)"); quit(a)
        }
        let a = relaunch(); card(a); pick(a, format: "Круговая"); a.buttons["card-close"].tap()
    }
    func begin2(_ a: XCUIApplication) {
        let t = a.switches["card-warmup-toggle"]; reveal(a, t); if (t.value as? String) == "1" { t.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap() }
        a.buttons["card-start"].tap(); _ = a.staticTexts["step"].waitForExistence(timeout: 12); sleep(12)
    }
    // Обход профиля: каждый пункт открывается, и из него есть выход
    func test25Profile() {
        for id in ["profile-edit", "profile-goals", "profile-steps", "profile-body", "profile-onboarding", "profile-gyms", "profile-quiet", "profile-notif", "integration-devices", "integration-health", "integration-scales"] {
            let a = relaunch(); a.buttons["tab-profile"].tap(); sleep(2); let b = a.buttons[id]
            guard reveal(a, b) else { note("Профиль \(id)", nil, "не найден на экране"); continue }
            let before = screenText(a); b.tap(); sleep(2); let after = screenText(a), sheets = a.navigationBars.count
            let exit = a.buttons.matching(NSPredicate(format: "label IN {'Закрыть','Готово','Отмена','Профиль','Назад','close'} OR identifier == 'BackButton'")).count
            let system = ["profile-notif", "integration-health", "integration-scales"].contains(id)   // открывают системное окно, в дереве приложения его нет
            note("Профиль \(id)", system ? nil : after != before && exit > 0, "изменился экран=\(after != before), выходов \(exit), заголовок \(a.navigationBars.allElementsBoundByIndex.last?.identifier ?? "-") (\(sheets))")
        }
    }
    // Цели нажатия меньше 44 pt на главных экранах
    func test26Targets() {
        let a = enter()
        for (tab, n) in [("tab-workouts", "Тренировки"), ("tab-exercises", "Упражнения"), ("tab-diary", "Дневник"), ("tab-feed", "Лента"), ("tab-progress", "Прогресс"), ("tab-profile", "Профиль")] {
            a.buttons[tab].tap(); sleep(3); let w = a.windows.firstMatch.frame
            let small = a.buttons.allElementsBoundByIndex.prefix(60).filter { !$0.identifier.isEmpty && w.contains($0.frame) && $0.frame.width > 0 && min($0.frame.width, $0.frame.height) < 43 }
            note("К6-кнопки меньше 44: \(n)", small.isEmpty, "\(small.count): " + small.prefix(8).map { "\($0.identifier) \(Int($0.frame.width))×\(Int($0.frame.height))" }.joined(separator: ", "))
        }
    }
}
