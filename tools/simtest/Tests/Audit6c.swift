import XCTest

/// Восьмая группа: плеер (вес, заново, следующее), площадки, список, ошибки входа.
extension Audit {
    private func alertButton(_ a: XCUIApplication, _ t: String) { let b = a.alerts.buttons[t]; if b.waitForExistence(timeout: 3) { b.tap(); sleep(1) } }
    func testC1Player() {
        continueAfterFailure = true
        let a = enter(); find(a, "Жим"); let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label BEGINSWITH 'Жим,'")).firstMatch
        if row.waitForExistence(timeout: 8) { row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 10) } else { a.terminate(); a.launch(); _ = enter(); card(a, reset: true) }
        begin(a); if a.buttons["weight-add"].exists { a.buttons["weight-add"].tap(); sleep(1) }
        if a.buttons["weight"].exists { for id in ["weight-plus", "weight-minus"] { press(a, a.buttons[id], id) }
            a.buttons["weight"].tap(); sleep(1); let f = a.alerts.textFields.firstMatch; if f.waitForExistence(timeout: 3) { f.typeText("12"); alertButton(a, "Сохранить"); note("кн-weight", a.buttons["weight"].label.contains("12"), a.buttons["weight"].label) }
            a.buttons["weight"].tap(); sleep(1); alertButton(a, "Отмена"); note("кн-weight-Отмена", a.buttons["weight"].label.contains("12"), a.buttons["weight"].label) } else { note("кн-weight", nil, "в плеере веса нет: \(screenText(a).prefix(120))"); dump(a, "c1") }
        quit(a)
    }
    func testC2Rest() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a); let r = a.staticTexts["reps"]; if r.exists { r.tap(); sleep(1); let f = a.textFields["reps-input"]; f.typeText("9"); a.buttons["reps-input-done"].tap(); sleep(1); note("кн-reps ввод", r.label == "9", r.label) }
        a.buttons["next"].tap(); sleep(2); for id in ["next-reps-plus", "next-reps-minus", "rest-plus", "rest-minus", "plus15", "minus15"] where a.buttons[id].exists { press(a, a.buttons[id], id) }
        dump(a, "rest"); if a.buttons["back"].exists { press(a, a.buttons["back"], "back", wait: 2) }; if a.buttons["restart"].exists { press(a, a.buttons["restart"], "restart") } else { note("кн-restart", nil, "есть только у упражнений на время") }
        press(a, a.buttons["skip"], "skip", wait: 2); quit(a)
    }
    /// Разминка: замена на другую и «Заново» у упражнения на время.
    func testC3Warmup() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); let t = a.switches["card-warmup-toggle"]; reveal(a, t); if (t.value as? String) == "0" { t.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(1) }
        reveal(a, a.buttons["card-start"]); a.buttons["card-start"].tap(); _ = a.staticTexts["step"].waitForExistence(timeout: 12); sleep(3)
        if a.buttons["next"].exists { a.buttons["next"].tap(); sleep(2) }; if a.buttons["back"].exists { a.buttons["back"].tap(); sleep(2) }; if a.buttons["restart"].exists { press(a, a.buttons["restart"], "restart") } else { note("кн-restart", nil, "не показалась") }
        let s = a.buttons["swap-routine"]; if s.exists { s.tap(); sleep(3); let o = by(a, "swap-WARMUP-").firstMatch.exists ? by(a, "swap-WARMUP-") : by(a, "swap-warmup-"); note("кн-swap: варианты", o.count > 0, "\(o.count)"); let b = a.staticTexts["step"].label; if o.count > 1 { o.element(boundBy: 1).tap(); sleep(3); note("кн-swap-warmup", !a.buttons["swap-cancel"].exists, "\(b) → \(a.staticTexts["step"].label)") } } else { note("кн-swap", nil, "нет кнопки"); dump(a, "warm") }
        quit(a)
    }
    func testC4Gym() {
        continueAfterFailure = true
        let a = enter(); guard openProfile(a, "profile-gyms") else { return }; let n = "Зал \(Int(Date().timeIntervalSince1970) % 100000)"
        a.buttons["gym-new-GYM"].tap(); sleep(2); fill(a, "gym-name", n); a.typeText("\n"); let t = a.switches.matching(NSPredicate(format: "identifier BEGINSWITH 'gm-'")).firstMatch; flip(a, t, "gm"); if (t.value as? String) == "0" { let k = t.switches.firstMatch; k.exists ? k.tap() : t.tap(); sleep(1) }
        a.buttons["gym-save"].tap(); sleep(3); let u = a.buttons["gym-use-\(n)"]; if reveal(a, u) { u.tap(); sleep(2); note("кн-gym-use", any(a, "gym-active-\(n)").exists, "стала действующей=\(any(a, "gym-active-\(n)").exists)") } else { note("кн-gym-use", any(a, "gym-active-\(n)").exists ? true : nil, "новая площадка сразу действующая=\(any(a, "gym-active-\(n)").exists)") }
        let d = a.buttons["gym-del-\(n)"]; reveal(a, d); d.tap(); sleep(1); let ok = a.buttons["gym-del-ok"].firstMatch; note("кн-gym-del спросил", ok.exists, ""); if ok.exists { ok.tap(); sleep(2); note("кн-gym-del-ok", !d.exists, "") }
    }
    func testC5List() {
        continueAfterFailure = true
        let a = enter(); find(a, "Дьявольский"); let r = a.buttons[devil]; _ = r.waitForExistence(timeout: 8); let was = r.label
        a.swipeUp(velocity: .slow); a.swipeDown(velocity: .slow); r.swipeRight(); sleep(1); let f = a.buttons.matching(NSPredicate(format: "label IN {'В избранное','Убрать из избранного'}")).allElementsBoundByIndex.last { $0.frame.width > 1 && $0.frame.minX >= 0 && $0.frame.minX < 40 }
        if let f { let l = f.label; f.tap(); sleep(2); r.swipeRight(); sleep(1); let g = a.buttons.matching(NSPredicate(format: "label IN {'В избранное','Убрать из избранного'}")).allElementsBoundByIndex.last { $0.frame.width > 1 && $0.frame.minX >= 0 && $0.frame.minX < 40 }; note("кн-смахнуть в избранное", g != nil && g!.label != l, "\(l) → \(g?.label ?? "нет")"); g?.tap(); sleep(1) } else { note("кн-смахнуть в избранное", nil, "кнопка не показалась (\(was.prefix(30)))") }
        a.buttons["workouts-reset-top"].tap(); sleep(1); a.buttons["filters-open"].tap(); sleep(2); by(a, "fex-").firstMatch.exists ? () : (); let c = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'filter-' OR identifier BEGINSWITH 'fmt-' OR label == 'Табата'")).firstMatch; if c.exists { c.tap(); sleep(1) } else { dump(a, "filters") }
        a.buttons["filters-done"].tap(); sleep(2); let g = by(a, "fchip-").firstMatch; if g.exists { let x = g.identifier; g.tap(); sleep(1); note("кн-метка фильтра", !a.buttons[x].exists, x) } else { note("кн-метка фильтра", nil, "метки нет") }
    }
    /// Оценка 1 из 7: «Свернуть», закрыть приложение, вернуться — «Записать в историю».
    func testC6Stale() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(2); a.terminate(); a.launch(); sleep(5)
        let pl = playing(a); note("Плеер вернулся после закрытия", pl || a.buttons["continue-workout"].exists, "плеер=\(pl), карточка «Идёт»=\(a.buttons["continue-workout"].exists)")
        if a.buttons["stale-save"].exists { press(a, a.buttons["stale-save"], "stale-save", wait: 3); quit(a) } else { note("кн-stale-save", nil, "показывается только у брошенной"); quit(a) }
    }
    func testC7Login() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); let l = a.buttons["profile-logout"]; reveal(a, l); l.tap(); sleep(1); let no = label(a, "Отмена"); if no.exists, no.isHittable { no.tap() } else { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.08)).tap() }; sleep(1); note("кн-выход-Отмена", l.exists, "")
        reveal(a, l); l.tap(); sleep(1); label(a, "Выйти").tap(); let e = a.textFields["login-email"]; note("кн-Выйти", e.waitForExistence(timeout: 8), "экран входа=\(e.exists)")
        let m = a.buttons["login-mode"]; press(a, m, "login-mode"); fill(a, "login-name", "Имя"); a.typeText("\n"); press(a, m, "login-mode обратно")
        e.tap(); e.typeText("qa@local.test"); let p = a.secureTextFields["login-password"]; p.tap(); sleep(1); p.typeText("netotparol"); a.buttons["login-button"].tap(); sleep(3); note("Вход с неверным паролем", any(a, "login-error").exists, any(a, "login-error").label)
        _ = relaunch()
    }
}
