import XCTest

/// Девятая группа: своя карточка (доступ, удаление), избранное, фильтр, строки редакторов, счётчики.
extension Audit {
    func testD1OwnCard() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); step(a, "card-cycles"); a.buttons["card-more"].tap(); let c = a.buttons["card-copy"]; _ = c.waitForExistence(timeout: 4); c.tap(); sleep(5); dump(a, "copy")
        note("кн-card-based-on есть у копии", reveal(a, any(a, "card-based-on")), "")
        let v = any(a, "card-visibility"); if reveal(a, v) { v.tap(); sleep(1); let o = a.buttons.matching(NSPredicate(format: "label CONTAINS 'Все' OR label CONTAINS 'всем'")).allElementsBoundByIndex.last { $0.isHittable }; note("кн-card-visibility", o != nil, "вариант «\(o?.label ?? "нет")»"); o?.tap(); sleep(2) } else { note("кн-card-visibility", nil, "не найдено") }
        a.buttons["card-more"].tap(); let d = a.buttons["card-delete"]; _ = d.waitForExistence(timeout: 4); guard d.exists else { note("кн-card-delete", nil, "нет: копия не открылась"); return }
        d.tap(); sleep(1); let no = label(a, "Отмена"); if no.exists, no.isHittable { no.tap() } else { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.05)).tap() }; sleep(1); note("кн-card-delete-Отмена", a.buttons["card-more"].exists, "карточка на месте")
        for _ in 0..<3 where !d.exists { a.buttons["card-more"].tap(); _ = d.waitForExistence(timeout: 4) }; d.tap(); let ok = a.buttons["card-delete-ok"].firstMatch; _ = ok.waitForExistence(timeout: 4); ok.tap(); sleep(3); note("кн-card-delete-ok", !a.buttons["card-more"].exists, "карточка закрылась")
    }
    func testD2Recorded() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a); let first = a.staticTexts["step"].label.components(separatedBy: "·").first ?? ""
        // До второго круга: там текущее упражнение уже записано в первом.
        a.buttons["next"].tap(); sleep(2); func name() -> String { a.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label).joined(separator: "|") }
        for _ in 0..<14 { if a.staticTexts["step"].exists, a.staticTexts["step"].label.contains("2/") || name().contains("Круг 2") || name().contains("2 / 3") || name().contains("2/3") { break }; if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(2) }; print("Д2 начало \(first) сейчас \(name())")
        func open() { a.buttons["edit-plan"].tap(); _ = a.buttons["pe-done"].waitForExistence(timeout: 5); sleep(1) }
        open(); step(a, "pe-rounds"); for _ in 0..<3 { a.swipeDown() }
        let r = a.buttons["pe-remove-current"]; if reveal(a, r) { r.tap(); sleep(1); let q = a.buttons["pe-remove-recorded"].firstMatch; note("кн-pe-remove-recorded спросил", q.exists, "про уже записанное"); if q.exists { q.tap(); sleep(2); note("кн-pe-remove-recorded", !a.buttons["pe-done"].exists, "сейчас \(a.staticTexts["step"].label)") } } else { note("кн-pe-remove-recorded", nil, "нет «Убрать из тренировки»"); dump(a, "d2") }
        if !a.buttons["pe-done"].exists { open() }; let it = by(a, "pe-item-").firstMatch; if reveal(a, it) { let id = it.identifier; it.swipeLeft(); sleep(1); let u = a.buttons.matching(NSPredicate(format: "label == 'Убрать'")).firstMatch; if u.exists { u.tap(); sleep(1); note("кн-смахнуть и убрать", !a.buttons[id].exists, id) } else { note("кн-смахнуть и убрать", nil, "кнопки нет") } }
        if a.buttons["pe-done"].exists { a.buttons["pe-done"].tap(); sleep(1) }; quit(a)
    }
    func testD3FilterFav() {
        continueAfterFailure = true
        var a = enter(); a.buttons["filters-open"].tap(); sleep(2); dump(a, "filters"); let t = a.buttons["fchip-Гиря"]; if t.waitForExistence(timeout: 5) { t.tap(); sleep(1); a.buttons["filters-done"].tap(); sleep(3); let g = a.buttons["Убрать: Гиря"]; note("Фильтр «Гиря» находит", by(a, "workout-").matching(NSPredicate(format: "identifier != 'workout-add'")).count > 0, any(a, "workouts-count").label); if g.exists { g.tap(); sleep(1); note("кн-метка фильтра", !a.buttons["Убрать: Гиря"].exists, "метка «Гиря» снята") } else { note("кн-метка фильтра", false, "после выбора «Гиря» метки нет"); dump(a, "chips") } } else { note("кн-метка фильтра", nil, "нет «Гиря»") }
        a = relaunch(); card(a); let h = a.buttons["card-fav"]; if h.label == "В избранное" { h.tap(); sleep(2) }; note("кн-card-fav", h.label == "Убрать из избранного", h.label); a.buttons["card-close"].tap(); sleep(1); a.buttons["tab-diary"].tap(); sleep(3)
        let f = a.buttons["diary-all-favorites"]; guard reveal(a, f) else { note("кн-fav-tabs", nil, "входа нет"); dump(a, "diary"); return }; f.tap(); sleep(2)
        let s = a.segmentedControls.firstMatch; if s.exists { var ok = true; for i in (0..<s.buttons.count).reversed() { let b = s.buttons.element(boundBy: i); b.tap(); sleep(1); ok = ok && b.isSelected }; note("кн-fav-tabs", ok, "вкладок \(s.buttons.count)") } else { note("кн-fav-tabs", nil, "переключателя нет"); dump(a, "fav") }
        let r = by(a, "favrow-").firstMatch; if r.exists { r.tap(); sleep(4); note("кн-favrow", playing(a) || a.buttons["card-close"].exists, "открылась тренировка"); if playing(a) { quit(a) } }
    }
    func testD4Editor() {
        continueAfterFailure = true
        let a = enter(); a.buttons["workout-add"].tap(); let c = a.buttons["workout-new"]; _ = c.waitForExistence(timeout: 4); c.tap(); _ = a.textFields["editor-name"].waitForExistence(timeout: 10); fill(a, "editor-name", "Строки"); a.typeText("\n")
        let add = a.buttons["editor-add-MAIN"]
        for k in [0, 2] { reveal(a, add); add.tap(); sleep(3); if k == 0 { let t = a.switches["pick-place"]; if t.exists { flip(a, t, "pick-place") } else { note("кн-pick-place", nil, "нет действующей площадки") } }; let p = picks(a).element(boundBy: k); if p.waitForExistence(timeout: 8) { p.tap() }; sleep(1) }
        let q = a.buttons.matching(identifier: "ex-up"), n = q.count; dump(a, "editor6"); let row = q.firstMatch; reveal(a, row); let y = row.frame.midY / a.frame.height; a.coordinate(withNormalizedOffset: .init(dx: 0.6, dy: y)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.05, dy: y))); sleep(1)
        let d = a.buttons.matching(NSPredicate(format: "label IN {'Delete','Удалить'}")).allElementsBoundByIndex.last { $0.isHittable }; d?.tap(); sleep(1); note("кн-редактор: удалить строку", a.buttons.matching(identifier: "ex-up").count < n, "\(n) → \(a.buttons.matching(identifier: "ex-up").count)")
        let f = any(a, "editor-format"); if reveal(a, f) { f.tap(); sleep(1); let o = a.cells.buttons["Подходы"].firstMatch, open = o.waitForExistence(timeout: 4); if open { o.tap(); sleep(2) }; reveal(a, f); note("кн-editor-format", open ? "\(f.label) \(f.value ?? "")".contains("Подходы") && !a.steppers["editor-cycles"].exists : nil, "стоит «\(f.label) \(f.value ?? "")», «Кругов» скрыто=\(!a.steppers["editor-cycles"].exists)") }
        label(a, "Отмена").tap(); sleep(1); let x = a.buttons["unsaved-discard"].firstMatch; note("кн-редактор: Отмена спросила", x.exists, ""); if x.exists { x.tap() }
    }
}
