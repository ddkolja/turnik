import XCTest

/// Четвёртая группа: обход элементов, которых не касался ни один тест. Каждое нажатие печатает «до → после».
extension Audit {
    func any(_ a: XCUIApplication, _ id: String) -> XCUIElement { a.descendants(matching: .any)[id].firstMatch }
/// Всё, что написано на экране, одним снимком дерева (поэлементно — десятки секунд). Адреса и рамки выброшены.
    func texts(_ a: XCUIApplication) -> String {
        a.debugDescription.components(separatedBy: "\n").filter { $0.contains("label:") || $0.contains("value:") }
            .filter { !$0.contains("topTimer") && !$0.contains("'rest-value'") && !$0.contains("'rest-elapsed'") && !$0.contains("'set-time'") && !$0.contains("'health'") && !$0.contains("StatusBar") }
            .map { $0.replacingOccurrences(of: "0x[0-9a-f]+, |\\{\\{.*?\\}\\}, ", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }.joined(separator: "·")
    }
    /// Нажать и сказать, изменилось ли хоть что-то на экране. Имя отметки: «кн-<метка>».
    @discardableResult func press(_ a: XCUIApplication, _ e: XCUIElement, _ id: String, wait: UInt32 = 1) -> Bool {
        _ = e.waitForExistence(timeout: 2); guard reveal(a, e) else { note("кн-\(id)", nil, "не найдена на экране"); return false }
        let b = texts(a); e.tap(); sleep(wait); let c = texts(a); note("кн-\(id)", b != c, b != c ? "экран изменился" : "на экране ничего не изменилось"); return b != c
    }
    @discardableResult func step(_ a: XCUIApplication, _ id: String) -> Bool { let s = a.steppers[id]; _ = s.waitForExistence(timeout: 2); guard reveal(a, s) else { note("кн-\(id)", nil, "не найден"); return false }
        // смотрим на сам счётчик: на экране вокруг может идти время или смениться надпись о сохранении
        func v() -> String { "\(s.label)|\(s.value ?? "")|" + s.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: ",") }
        let b0 = v(), t0 = texts(a); s.buttons.element(boundBy: 1).tap(); sleep(1); let c0 = v(), up = c0 != b0 || texts(a) != t0; s.buttons.element(boundBy: 0).tap(); sleep(1); note("кн-\(id)", up && v() == b0, "\(b0) → \(c0) → \(v())"); return up }
    func fill(_ a: XCUIApplication, _ id: String, _ t: String) { let f = a.textFields[id]; _ = f.waitForExistence(timeout: 2); guard reveal(a, f) else { note("кн-\(id)", nil, "поля нет"); return }
        f.tap(); let v = f.value as? String ?? ""; f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count + 1) + t); note("кн-\(id)", (f.value as? String ?? "").contains(t), "вписано «\(f.value as? String ?? "")»") }

    func test60Card() {
        let a = enter(); card(a, reset: true)
        for id in ["card-rest-plus", "card-rest-minus"] { press(a, a.buttons[id], id) }
        let order = a.buttons["card-reorder"]; reveal(a, order); note("кн-порядок на карточке", order.exists, "кнопка «Порядок»"); if order.exists { order.tap(); sleep(1); order.tap(); sleep(1) }   // пока упражнений больше одного
        firstItem(a).tap(); sleep(2); step(a, "ee-sets"); press(a, a.buttons.matching(NSPredicate(format: "label == 'Без отдыха'")).firstMatch, "ee-Без отдыха"); press(a, a.buttons["ee-remove"], "ee-remove", wait: 2)
        note("А1-убрать упражнение", items(a).count == 2, "на карточке осталось \(items(a).count)")
        let i = firstItem(a), n = items(a).count; i.swipeLeft(); sleep(1); let d = a.buttons.matching(NSPredicate(format: "label IN {'Delete','Удалить'}")).firstMatch; if d.exists { d.tap(); sleep(1) }; note("кн-строка смахнуть", items(a).count < n, "было \(n), стало \(items(a).count)")
        dump(a, "reorder")
        a.buttons["card-close"].tap()
    }
    func test61PlanEditor() {
        let a = enter(); card(a, reset: true); a.buttons["card-start"].tap(); _ = a.staticTexts["step"].waitForExistence(timeout: 12); sleep(2)
        func open() { let e = a.buttons["edit-plan"]; if !e.exists, a.buttons["pause"].exists { a.buttons["pause"].tap(); sleep(1); reveal(a, a.buttons["edit-workout"]); a.buttons["edit-workout"].tap() } else { e.tap() }; sleep(2) }
        open(); press(a, a.buttons["pe-rm-cooldown"], "pe-rm-cooldown", wait: 2); open(); press(a, a.buttons["pe-rm-warmup"], "pe-rm-warmup", wait: 3)
        for _ in 0..<20 where !(a.staticTexts["status"].exists && a.staticTexts["status"].label.contains("КРУГ")) { if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(1) }
        let s0 = a.staticTexts["step"].label; open(); a.buttons["pe-swap-next"].tap(); sleep(2); note("кн-pe-swap-next", a.staticTexts["step"].label != s0, "\(s0) → \(a.staticTexts["step"].label)")
        open(); dump(a, "pe"); for p in ["pe-down-", "pe-up-"] { press(a, by(a, p).firstMatch, p) }
        press(a, a.segmentedControls.buttons["По подходам"], "pe-format"); press(a, a.segmentedControls.buttons["По кругам"], "pe-format обратно")
        press(a, by(a, "pe-item-").firstMatch, "pe-item", wait: 2); let dn = a.buttons["ee-done"]; if dn.exists { dn.tap(); sleep(1) }
        press(a, a.buttons["pe-cancel"], "pe-cancel"); let ok = a.buttons["pe-cancel-ok"].firstMatch; if ok.waitForExistence(timeout: 3) { ok.tap(); sleep(2); note("А6-отменить правки", !a.buttons["pe-done"].exists, "крестик спросил и закрыл") }
        if a.buttons["pe-done"].exists { a.buttons["pe-done"].tap(); sleep(1) }
        open(); let s1 = a.staticTexts["step"].label; press(a, a.buttons["pe-remove-current"], "pe-remove-current", wait: 2); note("А2-убрать на ходу", a.staticTexts["step"].label != s1, "\(s1) → \(a.staticTexts["step"].label)"); if a.buttons["pe-done"].exists { a.buttons["pe-done"].tap(); sleep(1) }; quit(a)
    }
    func test62Pause() {
        let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(2); a.buttons["pause"].tap(); sleep(1)
        let e = a.buttons["done-edit-0"]; if press(a, e, "done-edit") { let f = a.textFields.allElementsBoundByIndex.last { $0.isHittable }; if let f { f.typeText("7") }; let s = a.buttons.matching(NSPredicate(format: "label == 'Сохранить'")).firstMatch; if s.exists { s.tap(); sleep(1) }; note("4-исправил число на паузе", e.label.contains("7") || texts(a).contains("7"), "в списке: \(e.exists ? "\(e.label) \(e.value ?? "")" : "нет")") }
        let r = a.buttons["done-remove-0"]; if press(a, r, "done-remove") { let y = a.buttons.matching(NSPredicate(format: "label == 'Удалить'")).firstMatch; if y.exists { y.tap(); sleep(1) }; note("4-удалил запись", !e.exists, "запись исчезла=\(!e.exists)") }
        for id in ["workout-log-open", "sound-settings", "pause-routines"] { press(a, a.buttons[id], id, wait: 2); for c in ["wlog-close", "swap-cancel", "BackButton"] where a.buttons[c].exists { a.buttons[c].tap(); sleep(1); break }; let g = a.buttons.matching(NSPredicate(format: "label IN {'Готово','Закрыть','Отмена'}")).firstMatch; if !a.buttons["resume"].isHittable, g.exists { g.tap(); sleep(1) } }
        dump(a, "pause2"); press(a, a.buttons["resume"], "resume"); quit(a)
    }
    func test63Profile() {
        let a = enter(); guard openProfile(a, "profile-edit") else { return }
        fill(a, "edit-name", "QA2"); fill(a, "edit-height", "181"); fill(a, "edit-weight", "80"); fill(a, "edit-target", "78"); press(a, a.buttons["edit-save"], "edit-save", wait: 3)
        note("Профиль: имя сохранилось", any(a, "profile-name").label == "QA2", any(a, "profile-name").label); _ = openProfile(a, "profile-edit"); fill(a, "edit-name", "ZZ"); a.buttons["edit-cancel"].tap(); let q = asked(a); note("Профиль: отмена с вопросом", q, q ? "спросило" : "введённое пропало молча"); if q { return }
        _ = openProfile(a, "profile-body"); fill(a, "body-weight", "81"); fill(a, "body-height", "182"); press(a, a.buttons["body-save"], "body-save", wait: 3); if a.buttons["body-close"].exists { a.buttons["body-close"].tap(); sleep(1) }
        _ = openProfile(a, "profile-steps"); step(a, "steps-goal"); _ = relaunch(); a.buttons["tab-profile"].tap(); sleep(2); press(a, a.buttons["weekly-5"], "weekly-5"); press(a, a.buttons["weekly-6"], "weekly-6")
    }
    func test64Editor() {
        let a = enter(); a.buttons["workout-add"].tap(); let c = a.buttons["workout-new"]; _ = c.waitForExistence(timeout: 4); c.tap(); sleep(2); let n = "Аудит \(Int(Date().timeIntervalSince1970) % 100000)"
        fill(a, "editor-name", n); a.typeText("\n"); step(a, "editor-cycles")
        for k in 0..<2 { let add = a.buttons["editor-add-MAIN"]; reveal(a, add); add.tap(); sleep(3); let p = picks(a).element(boundBy: k); if p.waitForExistence(timeout: 8) { p.tap() }; sleep(1) }
        dump(a, "editor"); press(a, a.buttons["ex-down"].firstMatch, "ex-down"); press(a, a.buttons.matching(identifier: "ex-up").element(boundBy: 1), "ex-up"); a.buttons["editor-save"].tap(); sleep(4); note("12-создал", !a.buttons["editor-save"].exists, any(a, "editor-error").exists ? any(a, "editor-error").label : "редактор закрылся")
        if a.buttons["card-close"].exists { a.buttons["card-close"].tap(); sleep(1) }; if a.textFields["editor-name"].exists { return }
        a.terminate(); a.launch(); sleep(5); find(a, n); let r = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label BEGINSWITH %@", n)).firstMatch; note("12-видна в списке", r.waitForExistence(timeout: 8), n); guard r.exists else { return }
        r.swipeLeft(); sleep(1); note("кн-строка списка смахнуть", nil, "кнопки: \(["Изменить", "Удалить"].filter { a.buttons[$0].exists })")
        let d = a.buttons.matching(NSPredicate(format: "label == 'Удалить'")).firstMatch; if d.exists { d.tap(); let q = asked(a); note("12-удаление с вопросом", q, q ? "спросило" : "удалилась сразу"); if q { a.buttons.matching(NSPredicate(format: "label == 'Удалить'")).allElementsBoundByIndex.last?.tap(); sleep(3) }; note("12-удалена", !r.exists, "строка исчезла=\(!r.exists)") }
    }
    func test65Session() {
        let a = enter(); a.buttons["tab-diary"].tap(); let rows = by(a, "history-open-"); guard rows.firstMatch.waitForExistence(timeout: 8) else { note("И1-запись", nil, "дневник пуст"); return }
        for i in 0..<min(8, rows.count) { let x = rows.element(boundBy: i); reveal(a, x); x.tap(); sleep(2); if !texts(a).contains("Без упражнений") { break }; a.buttons["BackButton"].tap(); sleep(1) }
        note("З6-график пульса в записи", texts(a).lowercased().contains("пульс"), String(screenText(a).suffix(260))); note("И3-продолжить законченную", a.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'продолжить'")).count > 0 ? true : nil, "кнопка «Продолжить» в записи"); a.buttons["session-edit"].tap(); sleep(2)
        press(a, a.buttons["se-replace-0"], "se-replace-0", wait: 2); let x = by(a, "se-ex-").firstMatch; note("И1-выбор замены", x.exists, "список упражнений"); let c = a.buttons.matching(NSPredicate(format: "label == 'Закрыть'")).allElementsBoundByIndex.last; c?.tap(); sleep(1)   // до ввода чисел: потом клавиатура закрывает кнопку
        let sk = a.switches["se-skip-0"]; if reveal(a, sk) { let v = "\(sk.value ?? "")"; sk.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(1); note("кн-se-skip-0", "\(sk.value ?? "")" != v, "\(v) → \(sk.value ?? "")") }; fill(a, "se-kg-0", "5"); fill(a, "se-kcal", "99"); 
        if a.buttons["se-delete-0"].exists { let d = a.buttons["se-delete-0"]; reveal(a, d); let m = a.textFields.count; d.tap(); let q = asked(a); sleep(2); note("И1-«Убрать» с вопросом", q, q ? "спросило" : "строка удалена сразу, полей было \(m), стало \(a.textFields.count)") }
    }
    func test66Misc() {
        var a = enter(); a.buttons["workout-add"].tap(); let v = a.buttons["workout-volume"]; _ = v.waitForExistence(timeout: 4); v.tap(); sleep(2); press(a, a.buttons["vol-pick"], "vol-pick", wait: 2); let e = by(a, "vol-ex-").firstMatch; if e.exists { e.tap(); sleep(1) }; for id in ["vol-plus", "vol-minus"] { press(a, a.buttons[id], id) }
        note("Сумма: предел цели", nil, "цель \(a.textFields["vol-goal"].value ?? "")"); a = relaunch(); press(a, a.buttons["filters-open"], "filters-open"); fill(a, "fex-field", "ганибал"); note("К1-фильтр по упражнению", by(a, "fex-pick-").count > 0, "подсказок \(by(a, "fex-pick-").count) на «ганибал»"); a = relaunch()
        a.buttons["workout-add"].tap(); _ = a.buttons["workout-log"].waitForExistence(timeout: 4); a.buttons["workout-log"].tap(); sleep(2); press(a, a.buttons["log-min-plus"], "log-min-plus"); press(a, a.buttons["log-min-minus"], "log-min-minus"); a = relaunch()
        for id in ["nav-programs", "nav-complexes", "nav-users", "nav-routines"] { press(a, a.buttons[id], id, wait: 3); a = relaunch() }
        a.buttons["tab-progress"].tap(); sleep(3); dump(a, "progress"); note("Прогресс", nil, String(screenText(a).suffix(300)))
    }
}
