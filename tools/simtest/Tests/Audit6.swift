import XCTest

/// Шестая группа: то, до чего пятая не дошла, и сценарий 13 (программа).
extension Audit {
    func test90Routines() {
        continueAfterFailure = true
        let a = enter(); let n = a.buttons["nav-routines"]; reveal(a, n); n.tap(); sleep(2); let w = a.buttons["practice-warmup"]; guard press(a, w, "practice-warmup", wait: 2) else { return }
        press(a, a.buttons["rb-open"], "rb-open", wait: 2); fill(a, "rb-name", "Мой набор"); a.typeText("\n")
        if press(a, a.buttons["rb-add"], "rb-add", wait: 3) { let p = picks(a).firstMatch; if p.waitForExistence(timeout: 6) { p.tap(); sleep(1) }; note("кн-набор-добавлено", a.steppers.count > 0, "счётчиков \(a.steppers.count)") }
        let s = a.steppers.firstMatch; if s.exists { let b = texts(a); s.buttons.element(boundBy: 1).tap(); sleep(1); note("кн-rb-item-x", texts(a) != b, s.label) }
        if a.buttons["rb-cancel"].exists { a.buttons["rb-cancel"].tap(); let q = asked(a); note("кн-rb-cancel", true, "нажата"); note("Набор: «Отмена» с вопросом", q, q ? "спросило" : "набор пропал молча") }
        let r = by(a, "routine-").firstMatch; guard press(a, r, "routine-x", wait: 2) else { return }; press(a, by(a, "ritem-").firstMatch, "ritem-x", wait: 2); let c = label(a, "Закрыть"); note("кн-набор-описание-Закрыть", c.exists ? true : nil, "\(c.exists)"); if c.exists { c.tap(); sleep(2) }; for _ in 0..<6 where !a.buttons["routine-start"].isHittable { a.swipeDown() }
        press(a, a.buttons["routine-start"], "routine-start", wait: 4); for _ in 0..<40 where a.buttons["next"].exists && !a.buttons["done"].exists { a.buttons["next"].tap(); usleep(700_000) }
        _ = a.buttons["done"].waitForExistence(timeout: 8); note("З8-итог набора", !screenText(a).contains("0:00"), String(screenText(a).suffix(220))); if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap(); sleep(1) }
    }
    /// Дыхание: в З8 владелец видел время 0. Ждём 25 с, завершаем с паузы и смотрим итог.
    func test91Breathing() {
        continueAfterFailure = true
        let a = enter(); let n = a.buttons["nav-routines"]; reveal(a, n); n.tap(); sleep(2); a.buttons["practice-breathing"].tap(); sleep(2); let r = by(a, "routine-").firstMatch; guard press(a, r, "дыхание-набор", wait: 2) else { return }
        press(a, a.buttons["routine-start"], "routine-start", wait: 25); note("З8-идёт", nil, String(screenText(a).suffix(160))); _ = a.buttons["done"].waitForExistence(timeout: 150); dump(a, "breath")
        let d = a.staticTexts["summary-duration"]; note("З8-время дыхания", d.exists ? d.label != "0:00" : nil, "время в итоге «\(d.exists ? d.label : "-")»; \(screenText(a).suffix(200))"); if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap(); sleep(1) }
    }
    func test92Program() {
        continueAfterFailure = true
        let a = enter(); let n = a.buttons["nav-programs"]; reveal(a, n); n.tap(); sleep(2); guard press(a, by(a, "program-").firstMatch, "program-x", wait: 2) else { return }
        if a.buttons["program-leave"].exists { reveal(a, a.buttons["program-leave"]); a.buttons["program-leave"].tap(); sleep(1); label(a, "Покинуть").tap(); sleep(2) }
        press(a, a.buttons["program-join"], "program-join", wait: 3); note("13-начал", a.buttons["program-leave"].exists, "«Покинуть» появилась=\(a.buttons["program-leave"].exists)"); press(a, a.buttons["week-tab-2"], "week-tab-2"); if a.buttons["week-tab-1"].exists { a.buttons["week-tab-1"].tap(); sleep(1) }
        if press(a, by(a, "day-1-").firstMatch, "day-x", wait: 4) { dump(a, "progday"); let s = a.buttons["card-start"]; if s.exists { s.tap(); sleep(6) }; note("13-день запускается", playing(a) || a.staticTexts["step"].exists, String(screenText(a).suffix(150))); if playing(a) { quit(a) } }
        _ = relaunch(); reveal(a, n); n.tap(); sleep(2); by(a, "program-").firstMatch.tap(); sleep(2); let l = a.buttons["program-leave"]; if reveal(a, l) { l.tap(); let q = asked(a); let y = label(a, "Покинуть"); if y.exists { y.tap(); sleep(2) }; note("13-покинуть", a.buttons["program-join"].exists, "вопрос=\(q), кнопка «Начать» вернулась=\(a.buttons["program-join"].exists)") }
    }
    func test93Volume() {
        continueAfterFailure = true
        let a = enter(); a.buttons["workout-add"].tap(); let v = a.buttons["workout-volume"]; _ = v.waitForExistence(timeout: 4); v.tap(); sleep(2); if a.buttons["vol-pick"].exists { a.buttons["vol-pick"].tap(); sleep(3); let e = by(a, "vol-ex-").firstMatch; if press(a, e, "vol-ex-x") {} }
        press(a, a.buttons["vol-start"], "vol-start"); fill(a, "vol-draft", "15"); press(a, a.buttons["vol-add"], "vol-add"); dump(a, "vol6")
        let row = a.cells.allElementsBoundByIndex.last { $0.isHittable && $0.staticTexts.allElementsBoundByIndex.contains { $0.label.contains("15") } }; row?.swipeLeft(); sleep(1); let d = label(a, "Удалить"); note("кн-vol-удалить подход", d.exists ? true : nil, "кнопка при смахивании=\(d.exists)"); if d.exists { d.tap(); sleep(1) }
    }
    func test94List() {
        continueAfterFailure = true
        let a = enter(); find(a, "Дьявольский микс"); let r = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-mbw'")).firstMatch; _ = r.waitForExistence(timeout: 8); if a.keyboards.firstMatch.exists { a.typeText("\n"); sleep(1) }
        func side() -> [String] { ["Избранное", "В избранное", "Убрать из избранного", "Изменить", "Удалить", "Сделать свою версию"].filter { a.buttons[$0].exists } }
        r.swipeRight(velocity: .slow); sleep(1); let one = side(); note("Список: смахнуть вправо", nil, "\(one)"); if let x = one.first(where: { $0 == "В избранное" || $0 == "Убрать из избранного" }) { a.buttons[x].firstMatch.tap(); sleep(2); note("кн-смахнуть-избранное", true, "«\(x)»") }
        r.swipeLeft(velocity: .slow); sleep(1); note("Список: смахнуть влево", nil, "\(side())"); r.press(forDuration: 1.2); sleep(1); note("Список: долгое нажатие", nil, "\(side())"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.03)).tap()
        _ = relaunch(); a.buttons["tab-diary"].tap(); sleep(2); let f = any(a, "diary-all-favorites"); for _ in 0..<60 where !f.exists { a.swipeUp(velocity: .fast) }; reveal(a, f); f.tap(); sleep(3); let w = by(a, "favrow-").firstMatch; if w.exists { press(a, w, "favrow-x", wait: 3); note("Избранное: открыть тренировку", a.buttons["card-start"].exists, "карточка=\(a.buttons["card-start"].exists)") } else { note("кн-favrow-x", nil, "избранных тренировок нет") }
    }
    func test95PauseSets() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); pick(a, format: "Подходы"); a.buttons["card-start"].tap(); _ = a.staticTexts["step"].waitForExistence(timeout: 12); sleep(2); for _ in 0..<30 where !screenText(a).contains("осталось") && !texts(a).contains("осталось") { if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(1) }
        let s0 = a.staticTexts["step"].label; a.buttons["pause"].tap(); sleep(1); press(a, a.buttons["sets-skip"], "sets-skip", wait: 2); note("В8-пропуск в подходах", a.staticTexts["step"].label != s0, "\(s0) → \(a.staticTexts["step"].label)"); quit(a)
        card(a); pick(a, format: "Круговая"); a.buttons["card-more"].tap(); sleep(1); press(a, a.buttons["card-reset"], "card-reset"); let y = label(a, "Вернуть оригинал"); if y.exists, y.isHittable { y.tap(); sleep(2) }; if a.buttons["card-close"].exists { a.buttons["card-close"].tap() }
    }
    func test96SessionAdd() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-diary"].tap(); let rows = by(a, "history-open-"); guard rows.firstMatch.waitForExistence(timeout: 8) else { return }; rows.firstMatch.tap(); sleep(2); a.buttons["session-edit"].tap(); sleep(2)
        let f = a.textFields["se-add-reps"]; for _ in 0..<6 where !(f.exists && f.isHittable) { a.swipeUp(velocity: .slow); sleep(1) }; dump(a, "se6"); guard f.exists else { note("кн-se-add-reps", nil, "не дошёл до поля"); return }
        f.tap(); f.typeText("12 10 8"); note("кн-se-add-reps", (f.value as? String ?? "").contains("12"), "\(f.value ?? "")"); a.typeText("\n"); let b = a.buttons["se-add"]; if b.exists { b.tap(); sleep(3); let e = by(a, "se-ex-").firstMatch; note("кн-se-add", e.exists, "список открылся=\(e.exists)"); if e.exists { let t = e.label; e.tap(); sleep(4); note("И1-добавить упражнение", texts(a).contains(String(t.prefix(12))) , "«\(t)» — окно правки открыто=\(a.buttons["se-close"].exists)") } }
    }

    /// Б6: «Авто-отдых» включён посреди упражнения — по концу отсчёта должен начаться отдых. Берём короткий подход.
    func test97AutoRestLive() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a); func left() -> String { a.staticTexts.allElementsBoundByIndex.map(\.label).first { $0.range(of: #"^-?\d+ с$"#, options: .regularExpression) != nil } ?? "-" }
        a.buttons["player-settings"].tap(); sleep(1); let s = a.switches["snd-autorest"]; reveal(a, s); let b = "\(s.value ?? "")"; if b == "0" { flipOnce(s) }; let on = "\(s.value ?? "")"; a.buttons["snd-done"].tap(); sleep(1); let l = left(), t0 = Date(), rest = any(a, "rest-value")
        let ok = rest.waitForExistence(timeout: 110); note("Б6-авто-отдых на ходу", ok, "переключатель \(b) → \(on), отсчёт был «\(l)», отдых начался=\(ok) через \(Int(Date().timeIntervalSince(t0))) с; \(screenText(a).suffix(120))")
        if a.buttons["player-settings"].exists { a.buttons["player-settings"].tap(); sleep(1); reveal(a, s); if b == "0" { flipOnce(s) }; a.buttons["snd-done"].tap() }; quit(a)
    }
    func flipOnce(_ s: XCUIElement) { s.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(1) }
}
