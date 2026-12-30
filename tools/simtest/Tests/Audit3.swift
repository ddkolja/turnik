import XCTest

/// Третья группа: анкета, площадки, лента, запись вручную, своя тренировка, отдых «−15», опасные действия без вопроса.
extension Audit {
    /// Появился ли вопрос «точно?» после нажатия.
    func asked(_ a: XCUIApplication) -> Bool { sleep(1); return a.alerts.firstMatch.exists || a.sheets.firstMatch.exists }
    func openProfile(_ a: XCUIApplication, _ id: String) -> Bool { a.buttons["tab-profile"].tap(); sleep(2); let b = a.buttons[id]; guard reveal(a, b) else { return false }; b.tap(); sleep(2); return true }

    func test30Onboarding() {
        let a = enter(); guard openProfile(a, "profile-onboarding") else { note("1-анкета", nil, "не открылась"); return }
        for _ in 0..<45 {
            if a.descendants(matching: .any)["onb-result"].firstMatch.exists || a.descendants(matching: .any)["onb-workout"].firstMatch.exists { break }
            let o = by(a, "onb-opt-").firstMatch; if o.exists, !a.buttons["onb-next"].isEnabled || o.isHittable { o.tap() }
            let n = a.textFields["onb-number"]; if n.exists, !a.buttons["onb-next"].isEnabled { n.tap(); n.typeText(a.staticTexts["onb-title"].label.contains("рост") ? "180" : "80") }
            if a.buttons["onb-next"].exists, a.buttons["onb-next"].isEnabled { a.buttons["onb-next"].tap() }; sleep(1)
        }
        sleep(3); dump(a, "onb"); let w = a.descendants(matching: .any)["onb-workout"].firstMatch
        guard w.exists else { note("1-подбор", nil, "до результата не дошли: \(screenText(a).suffix(250))"); return }
        w.tap(); sleep(2); note("1-подобранная открывается", a.buttons["card-start"].exists || a.buttons["workout-start"].exists, "нажал на подобранную тренировку: карточка=\(a.buttons["card-start"].exists); \(screenText(a).suffix(160))")
    }
    func test31Gym() {
        let a = enter(); guard openProfile(a, "profile-gyms") else { note("Площадки", nil, "не открылись"); return }
        let n = "Аудит \(Int(Date().timeIntervalSince1970) % 10000)"; a.buttons["gym-new-STREET"].tap(); let f = a.textFields["gym-name"]; _ = f.waitForExistence(timeout: 5)
        f.tap(); f.typeText(n); a.buttons["gym-save"].tap(); let d = a.buttons["gym-del-\(n)"]; note("Площадка создаётся", d.waitForExistence(timeout: 8), n)
        guard d.exists else { return }; reveal(a, d); d.tap(); let q = asked(a); sleep(2); note("Площадка: удаление с вопросом", q, q ? "спросило" : "удалилась сразу=\(!d.exists)")
    }
    func test32Feed() {
        let a = enter(); a.buttons["tab-feed"].tap(); sleep(3); let t = "аудит \(Int(Date().timeIntervalSince1970) % 100000)"
        let f = a.descendants(matching: .any)["feed-text"].firstMatch; guard reveal(a, f) else { note("14-пост", nil, "поля нет"); return }
        f.tap(); f.typeText(t); a.buttons["feed-send"].tap(); sleep(4); let p = a.staticTexts[t].firstMatch; note("14-пост", p.exists, "пост «\(t)» в ленте"); a.swipeDown(); sleep(2); dump(a, "feed")
        let l = by(a, "post-like-").firstMatch; if reveal(a, l) { let b = l.label; l.tap(); sleep(2); note("14-лайк", l.label != b, "\(b) → \(l.label)") }
        let c = by(a, "post-comments-").firstMatch; if reveal(a, c) { c.tap(); let x = a.descendants(matching: .any)["comment-text"].firstMatch; _ = x.waitForExistence(timeout: 5); x.tap(); x.typeText("ответ"); a.buttons["comment-send"].tap(); sleep(3)
            let del = by(a, "comment-del-").firstMatch; note("14-комментарий", del.exists, "комментарий появился"); if del.exists { del.tap(); let q = asked(a); note("14-комментарий: удаление с вопросом", q, q ? "спросило" : "удалён сразу=\(!del.exists)"); if q { a.buttons.matching(NSPredicate(format: "label CONTAINS 'Удалить'")).allElementsBoundByIndex.last?.tap() } }
            if a.buttons["comments-close"].exists { a.buttons["comments-close"].tap(); sleep(1) } }
        let m = by(a, "post-menu-").firstMatch; if reveal(a, m) { m.tap(); sleep(1); let d = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Удалить'")).firstMatch
            guard d.exists else { note("14-удаление", nil, "в меню нет «Удалить»"); return }; d.tap(); let q = asked(a); sleep(1); note("14-пост: удаление с вопросом", q, q ? "спросило" : "удалён сразу=\(!p.exists)") }
    }
    func test33ManualLog() {
        let a = enter(); a.buttons["workout-add"].tap(); let l = a.buttons["workout-log"]; _ = l.waitForExistence(timeout: 4); l.tap()
        let n = a.textFields["log-name"]; guard n.waitForExistence(timeout: 6) else { note("11-внести", nil, "окно не открылось"); return }
        n.tap(); n.typeText("Аудит вручную"); a.buttons["log-add-ex"].tap(); let e = by(a, "log-ex-").firstMatch; guard e.waitForExistence(timeout: 10) else { note("11-внести", nil, "нет списка"); return }; let ex = e.label; e.tap(); sleep(1)
        let i = a.textFields["log-input-0"]; if reveal(a, i) { i.tap(); i.typeText("12") }; let add = a.buttons["log-add-0"]; reveal(a, add); add.tap(); sleep(1)
        a.buttons["log-close"].tap(); let q = asked(a); note("11-закрытие без вопроса", q, q ? "спросило" : "введённое («\(ex)», 12) пропало молча: \(!n.exists)"); dump(a, "log")
    }
    func test34OwnWorkout() {
        let a = enter(); a.buttons["workout-add"].tap(); sleep(1); dump(a, "addmenu"); let c = a.buttons.matching(NSPredicate(format: "identifier == 'workout-create' OR label CONTAINS[c] 'своя' OR label CONTAINS[c] 'создать'")).firstMatch
        guard c.exists else { note("12-своя", nil, "пункта нет: \(a.buttons.allElementsBoundByIndex.suffix(6).map(\.label))"); return }; c.tap()
        let n = a.textFields["editor-name"]; guard n.waitForExistence(timeout: 6) else { note("12-своя", nil, "редактор не открылся"); return }
        n.tap(); n.typeText("Аудит своя"); a.buttons["editor-cancel"].tap(); let q = asked(a); note("12-отмена с вопросом", q, q ? "спросило" : "введённое пропало молча: \(!n.exists)")
    }
    // В9: быстрые «−15 с» на отдыхе
    func test35RestMinus() {
        let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(1); dump(a, "rest2")
        let m = a.buttons.matching(NSPredicate(format: "label CONTAINS '15' AND (label CONTAINS '−' OR label CONTAINS '-' OR label CONTAINS[c] 'меньше' OR label CONTAINS[c] 'убав')")).firstMatch
        guard m.exists else { note("В9", nil, "кнопки «−15» нет: \(a.buttons.allElementsBoundByIndex.map { $0.identifier + "/" + $0.label }.suffix(14))"); quit(a); return }
        for _ in 0..<5 where m.exists { m.tap() }; sleep(2); let s = a.staticTexts["step"]; note("В9-быстро пять раз", s.exists && a.buttons["next"].exists, "после пяти нажатий: \(a.staticTexts["status"].exists ? a.staticTexts["status"].label : "-") \(s.exists ? s.label : "-")"); quit(a)
    }
    // 8: приложение убито на упражнении и на паузе в круговой
    func test36Kill() {
        var a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(1); a.buttons["pause"].tap(); sleep(1); a.terminate(); a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.launch(); sleep(6)
        note("8-убили на паузе", playing(a) || a.buttons["continue-workout"].exists, "плеер=\(playing(a)), «Продолжить»=\(a.buttons["continue-workout"].exists)"); if !playing(a), a.buttons["continue-workout"].exists { a.buttons["continue-workout"].tap(); sleep(2) }
        note("8-место", nil, String(screenText(a).suffix(260))); quit(a)
    }

    // 7: сервер выключили посреди тренировки. Скрипт run_audit_offline.sh гасит и поднимает его по файлам-отметкам.
    func test50Offline() {
        let fm = FileManager.default; let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(1); fm.createFile(atPath: "/tmp/audit_off_ready", contents: nil)
        for _ in 0..<60 where !fm.fileExists(atPath: "/tmp/audit_off_down") { sleep(1) }
        if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(1); if a.buttons["next"].exists { a.buttons["next"].tap() }
        a.buttons["pause"].tap(); let f = a.buttons["finish"]; _ = f.waitForExistence(timeout: 5); reveal(a, f); f.tap(); sleep(1)
        for t in ["Завершить", "Закончить", "Завершить тренировку"] where a.sheets.buttons[t].exists || a.alerts.buttons[t].exists { (a.sheets.buttons[t].exists ? a.sheets.buttons[t] : a.alerts.buttons[t]).tap(); break }
        let d = a.buttons["done"]; note("7-итог без сети", d.waitForExistence(timeout: 15), "итог открылся"); sleep(8); dump(a, "offline_summary"); note("7-что сказано", nil, String(screenText(a).prefix(700)))
        if d.exists { reveal(a, d); d.tap(); sleep(3) }
        // без сети: карточка, список, поиск
        for (tab, n) in [("tab-workouts", "Тренировки"), ("tab-exercises", "Упражнения"), ("tab-diary", "Дневник"), ("tab-feed", "Лента"), ("tab-progress", "Прогресс"), ("tab-profile", "Профиль")] { a.buttons[tab].tap(); sleep(3); note("7-без сети \(n)", nil, String(screenText(a).prefix(260))); XCTAssertFalse(a.staticTexts.matching(NSPredicate(format: "label CONTAINS 'connect to the server' OR label CONTAINS 'offline'")).firstMatch.exists, "\(n): без сети английский текст системы") }
        a.buttons["tab-workouts"].tap(); let l = by(a, "post-like-"); _ = l
        card(a); a.buttons["card-start"].tap(); let off = a.alerts.buttons["Тренироваться без сети"]; if off.waitForExistence(timeout: 8) { off.tap(); sleep(2) }; dump(a, "offline_start"); note("7-старт без сети", a.staticTexts["step"].waitForExistence(timeout: 12) || a.buttons["pause"].exists, String(screenText(a).suffix(200))); if playing(a) { quit(a) }
        a.terminate(); fm.createFile(atPath: "/tmp/audit_off_done", contents: nil)
    }
}
