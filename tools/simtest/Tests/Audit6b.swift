import XCTest

/// Седьмая группа: кнопки, которых не касался ни один прошедший прогон (audit.tsv, «не проверено»).
extension Audit {
    private func plus(_ a: XCUIApplication, _ id: String) { a.buttons["workout-add"].tap(); let b = a.buttons[id]; _ = b.waitForExistence(timeout: 4); b.tap(); sleep(2) }
    private func openPlan(_ a: XCUIApplication) { a.buttons["edit-plan"].tap(); _ = a.buttons["pe-done"].waitForExistence(timeout: 5); sleep(1) }
    /// Сегменты: нажать каждый и посмотреть, что выбран он.
    private func segments(_ a: XCUIApplication, _ id: String) {
        let s = a.segmentedControls[id].exists ? a.segmentedControls[id] : a.segmentedControls.firstMatch
        guard s.waitForExistence(timeout: 5) else { note("кн-\(id)", nil, "переключателя нет"); return }
        var ok = true; let n = s.buttons.count
        for i in (0..<n).reversed() { let b = s.buttons.element(boundBy: i); b.tap(); sleep(1); ok = ok && b.isSelected }
        note("кн-\(id)", ok && n > 1, "вариантов \(n), каждый выбирается=\(ok)")
    }

    func testB1Plan() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a)
        let s0 = a.staticTexts["step"].label
        openPlan(a); press(a, a.buttons["pe-skip"], "pe-skip", wait: 2); note("pe-skip увёл с упражнения", a.staticTexts["step"].label != s0 || a.staticTexts["rest-value"].exists, "\(s0) → \(a.staticTexts["step"].label)")
        if a.buttons["next"].exists { a.buttons["next"].tap(); sleep(2) }
        openPlan(a); let n = by(a, "pe-item-").count
        if a.buttons["pe-add-current"].exists { press(a, a.buttons["pe-add-current"], "pe-add-current", wait: 3); let p = picks(a).element(boundBy: 3); _ = p.waitForExistence(timeout: 8); let nm = p.label.components(separatedBy: ",")[0]; p.tap(); sleep(2)
            openPlan(a); let it = by(a, "pe-item-").matching(NSPredicate(format: "label CONTAINS %@", nm)).firstMatch; note("добавилось после этого", reveal(a, it), "«\(nm)» в списке=\(it.exists)"); for _ in 0..<3 { a.swipeDown() } }
        step(a, "pe-rounds")
        let c = by(a, "pe-cycle-").matching(NSPredicate(format: "identifier != 'pe-cycle-rest'")); press(a, c.element(boundBy: 2), "pe-cycle-x")
        press(a, a.buttons["pe-save"], "pe-save", wait: 3); note("pe-save сохранил", a.buttons["pe-save"].label.contains("Сохранено"), a.buttons["pe-save"].label)
        let r = a.buttons["pe-restore"]; reveal(a, r); r.tap(); sleep(1); let ok = label(a, "Вернуть как была"); note("кн-Вернуть как была: вопрос", ok.exists, "\(ok.exists)"); if ok.exists { ok.tap(); sleep(2) }
        openPlan(a); note("кн-Вернуть как была", by(a, "pe-item-").count == n, "упражнений впереди \(by(a, "pe-item-").count), до правки \(n)"); a.buttons["pe-done"].tap(); sleep(1); quit(a)
    }
    /// Записал порцию, перешёл дальше, удалил запись на паузе — должен вернуться к тому же упражнению.
    func testB2SetsDelete() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); reveal(a, a.buttons["card-by-sets"]); let q = a.segmentedControls.buttons["По подходам"]
        if q.exists { reveal(a, q); q.tap(); sleep(2) } else { a.buttons["card-by-sets"].tap(); sleep(2) }
        begin(a); let t = a.staticTexts["target-left"]; let s0 = a.staticTexts["step"].label, was = t.label
        let start = a.buttons["next"], r = a.staticTexts["reps"]; if !r.exists { start.tap(); sleep(1) }
        r.tap(); sleep(1); a.textFields["reps-input"].typeText("30"); a.buttons["reps-input-done"].tap(); sleep(1); a.buttons["next"].tap(); sleep(2)
        let s1 = a.staticTexts["step"].label; note("Подходы: перешёл дальше", s1.caseInsensitiveCompare(s0) != .orderedSame, "\(s0) (\(was)) → \(s1)")
        a.buttons["pause"].tap(); sleep(1); let d = a.buttons["done-remove-0"]; reveal(a, d); d.tap(); sleep(1); label(a, "Удалить").tap(); sleep(1)
        reveal(a, a.buttons["resume"]); a.buttons["resume"].tap(); sleep(2); dump(a, "setsdelete")
        note("Подходы: удалил запись — вернулся", a.staticTexts["step"].label.caseInsensitiveCompare(s0) == .orderedSame, "сейчас \(a.staticTexts["step"].label), осталось \(t.exists ? t.label : "—")"); quit(a); card(a, reset: true); a.buttons["card-close"].tap()
    }
    func testB3Card() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); step(a, "card-cycles")
        press(a, a.buttons["card-based-on"], "card-based-on"); let v = a.buttons["card-visibility"]; if v.exists { press(a, v, "card-visibility") } else { note("кн-card-visibility", nil, "у чужой тренировки её нет") }
        if a.buttons["card-close"].exists { a.buttons["card-close"].tap(); sleep(1) }
        let c = a.buttons["workouts-count"]; if c.exists { press(a, c, "workouts-count") } else { note("кн-workouts-count", nil, "нет на экране") }
    }
    func testB4Create() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-exercises"].tap(); sleep(3); if !a.buttons["ex-add"].exists { dump(a, "exlist") }
        press(a, by(a, "ex-mg-").element(boundBy: 1), "ex-mg", wait: 2)
        a.buttons["ex-add"].tap(); sleep(2); let n = "Проверка \(Int(Date().timeIntervalSince1970) % 100000)"; fill(a, "new-ex-name", n); a.typeText("\n")
        for t in ["TIME", "REPS"] { press(a, a.buttons["new-type-\(t)"], "new-type-\(t)") }
        for f in a.textFields.allElementsBoundByIndex where f.identifier != "new-ex-name" { if reveal(a, f) { let b = f.value as? String ?? ""; f.tap(); f.typeText("5"); note("кн-поле «\(f.placeholderValue ?? f.label)»", (f.value as? String ?? "") != b, "\(b) → \(f.value ?? "")") } }
        let s = a.steppers.firstMatch; if s.exists, reveal(a, s) { let b = texts(a); s.buttons.element(boundBy: 1).tap(); sleep(1); note("кн-сложность", texts(a) != b, "") }
        dump(a, "newex"); press(a, a.buttons["new-ex-save"], "new-ex-save", wait: 3); note("своё упражнение создано", !a.buttons["new-ex-save"].exists, any(a, "new-ex-error").exists ? any(a, "new-ex-error").label : "окно закрылось")
        if a.buttons["new-ex-cancel"].exists { a.buttons["new-ex-cancel"].tap() }
    }
    func testB5LogVolume() {
        continueAfterFailure = true
        let a = enter(); plus(a, "workout-log"); a.buttons["log-add-ex"].tap(); sleep(3); let s = a.searchFields.allElementsBoundByIndex.last { $0.isHittable } ?? a.searchFields.firstMatch; s.tap(); sleep(1); s.typeText("гантел\n"); sleep(1); by(a, "log-ex-").firstMatch.tap(); sleep(1)
        fill(a, "log-input-0", "12"); a.buttons["log-add-0"].tap(); fill(a, "log-input-0", "10"); a.buttons["log-add-0"].tap(); sleep(1)
        for t in ["+", "−"] { let b = label(a, t); if b.exists { press(a, b, "вес \(t)") } else { note("кн-вес \(t)", nil, "упражнение без веса") } }
        let n = by(a, "log-set-").count; by(a, "log-set-").firstMatch.tap(); sleep(1); note("кн-log-set", by(a, "log-set-").count == n - 1, "\(n) → \(by(a, "log-set-").count)")
        let sv = label(a, "Записать"); dump(a, "log"); if sv.exists { reveal(a, sv); sv.tap(); sleep(3); note("запись вручную сохранена", any(a, "log-saved").exists || !a.buttons["log-add-ex"].exists, String(texts(a).suffix(120))) }
        var b = relaunch(); plus(b, "workout-log"); b.buttons["log-add-ex"].tap(); sleep(3); by(b, "log-ex-").firstMatch.tap(); sleep(1); let r = b.buttons["log-remove-0"]; r.tap(); sleep(1); note("кн-log-remove", !b.buttons["log-remove-0"].exists, "")
        b = relaunch(); plus(b, "workout-volume"); b.buttons["vol-pick"].tap(); sleep(2); by(b, "vol-ex-").firstMatch.tap(); sleep(1); fill(b, "vol-goal", "50"); b.typeText("\n"); if b.buttons["vol-start"].exists { reveal(b, b.buttons["vol-start"]); b.buttons["vol-start"].tap(); sleep(1) }
        let k = by(b, "vol-quick-").firstMatch; if k.exists { k.tap(); b.buttons["vol-add"].tap(); sleep(1) }; dump(b, "vol")
        let z = b.buttons["vol-sets"].firstMatch; if z.exists { press(b, z, "vol-sets"); let y = label(b, "Удалить"); if y.exists { y.tap(); sleep(1) } } else { note("кн-vol-sets", nil, "нет на экране") }
    }
    func testB6Profile() {
        continueAfterFailure = true
        let a = enter(); guard openProfile(a, "profile-edit") else { return }
        for p in ["gender-", "goal-", "level-", "place-"] { let q = by(a, p); let u = q.allElementsBoundByIndex.first { !$0.isSelected } ?? q.firstMatch; press(a, u, p) }
        let t = a.switches.firstMatch; flip(a, t, "дата рождения"); if (t.value as? String) == "0" { t.switches.firstMatch.tap(); sleep(1) }; note("кн-дата рождения: выбор", a.datePickers.firstMatch.exists, "")
        a.buttons["edit-cancel"].tap(); sleep(1); let u = a.buttons["unsaved-discard"].firstMatch; if u.exists { u.tap(); sleep(1) }
        if reveal(a, a.switches["reminder-on"]) { flip(a, a.switches["reminder-on"], "reminder-on"); let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard"); if sb.alerts.firstMatch.exists { sb.alerts.buttons.element(boundBy: 1).tap() } }
        if (a.switches["reminder-on"].value as? String) == "0" { a.switches["reminder-on"].coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(1) }; note("кн-reminder-time", any(a, "reminder-time").exists, "время показано=\(any(a, "reminder-time").exists)")
        a.buttons["tab-progress"].tap(); sleep(3); for id in ["cal-prev", "cal-next"] { press(a, a.buttons[id], id, wait: 2) }
        if let d = by(a, "cal-day-").allElementsBoundByIndex.first(where: { let v = "\($0.value ?? "")"; return v.contains("тренировок") }) { press(a, d, "cal-day") } else { note("кн-cal-day", nil, "дней с тренировками нет: \(by(a, "cal-day-").firstMatch.value ?? "")") }
    }
    func testB7Tabs() {
        continueAfterFailure = true
        var a = enter(); a.buttons["tab-diary"].tap(); sleep(2); let f = a.buttons["diary-all-favorites"].exists ? a.buttons["diary-all-favorites"] : a.buttons["diary-favorites"]; if reveal(a, f) { f.tap(); sleep(2); segments(a, "fav-tabs") } else { note("кн-fav-tabs", nil, "входа нет") }
        a = relaunch(); a.buttons["nav-complexes"].tap(); sleep(3); segments(a, "cx-tabs")
        a = relaunch(); a.buttons["nav-users"].tap(); sleep(3); let w = by(a, "community-").firstMatch; if w.exists { press(a, w, "community", wait: 2) } else { note("кн-community", nil, "открытых чужих тренировок нет") }
        a = relaunch(); a.buttons["filters-open"].tap(); sleep(2); fill(a, "fex-field", "подтяг"); sleep(1); press(a, by(a, "fex-pick-").firstMatch, "fex-pick")
        a = relaunch(); a.buttons["tab-feed"].tap(); sleep(3); a.buttons["feed-attach"].exists ? note("пункт 4: кнопка фото", a.buttons["feed-attach"].frame.height >= 44, "\(a.buttons["feed-attach"].frame.size)") : note("пункт 4: кнопка фото", nil, "нет на экране")
        for p in ["post-like-", "post-comments-"] { let b = by(a, p).firstMatch; if b.exists { note("пункт 4: \(p)", b.frame.height >= 43.9 && b.frame.width >= 43.9, "\(b.frame.size)") } }
    }
}
