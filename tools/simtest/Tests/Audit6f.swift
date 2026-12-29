import XCTest

/// Одиннадцатая группа: кнопки, до которых не доходил ни один прогон.
extension Audit {
    private func val(_ a: XCUIApplication, _ id: String) -> String { a.textFields[id].firstMatch.value as? String ?? "" }
    private func hide(_ a: XCUIApplication) { if a.buttons["seconds-done"].exists { a.buttons["seconds-done"].tap() } else if a.keyboards.firstMatch.exists { a.swipeDown(velocity: .slow) }; usleep(500_000) }
    /// Кнопки «−» и «+» у числового поля: берём соседей по строке.
    private func steps(_ a: XCUIApplication, _ id: String, _ name: String) {
        let f = a.textFields[id].firstMatch; guard reveal(a, f) else { note("кн-\(name) ±", nil, "поля нет"); return }
        func b(_ l: String) -> XCUIElement? { a.buttons.matching(NSPredicate(format: "label == %@", l)).allElementsBoundByIndex.first { abs($0.frame.midY - f.frame.midY) < 12 } }
        let v0 = val(a, id); b("Больше")?.tap(); usleep(700_000); let v1 = val(a, id); b("Меньше")?.tap(); usleep(700_000); let v2 = val(a, id)
        note("кн-\(name) ±", v0 != v1 && v2 == v0, "\(v0) → \(v1) → \(v2)")
    }
    private func preset(_ a: XCUIApplication, _ prefix: String, _ field: String) {
        let all = by(a, prefix).allElementsBoundByIndex.filter { Int($0.label.filter(\.isNumber)) != nil }
        guard let p = all.first(where: { !$0.isSelected && $0.label.filter(\.isNumber) != val(a, field) }) else { note("кн-\(prefix) готовое число", nil, "кнопок \(by(a, prefix).count)"); return }
        guard reveal(a, p) else { note("кн-\(prefix) готовое число", nil, "не найдено"); return }
        let l = p.label; p.tap(); sleep(1); note("кн-\(prefix) готовое число", val(a, field) == l.filter(\.isNumber) || (l.filter(\.isNumber).isEmpty && val(a, field) == "0"), "«\(l)» → поле \(val(a, field))")
    }
    private func handles(_ a: XCUIApplication) -> [XCUIElement] {
        a.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'eorder' OR label CONTAINS 'eorder' OR label BEGINSWITH 'Изменить порядок' OR label BEGINSWITH 'Переупорядочить'")).allElementsBoundByIndex.filter { $0.isHittable && $0.frame.width < 80 }.sorted { $0.frame.minY < $1.frame.minY }
    }

    private func reorder(_ a: XCUIApplication, _ name: String) {
        let q = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder' OR label BEGINSWITH 'Переупорядочить'"))
        func order() -> [String] { q.allElementsBoundByIndex.map(\.label) }
        let first = q.firstMatch; guard first.waitForExistence(timeout: 3), reveal(a, first) else { note("кн-\(name)", nil, "ручек \(q.count)"); return }
        let before = order(), c = first.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        c.press(forDuration: 0.6, thenDragTo: c.withOffset(.init(dx: 0, dy: 230))); sleep(2); if order().isEmpty { dump(a, "f_after_reorder") }
        note("кн-\(name)", order() != before, "\(before.prefix(3)) → \(order().prefix(3))")
    }

    func testF1Editor() {
        continueAfterFailure = true
        let a = enter(); let n = a.buttons["workout-new"]; for _ in 0..<4 where !n.exists { a.buttons["workout-add"].tap(); _ = n.waitForExistence(timeout: 3) }; n.tap(); sleep(2)
        guard a.buttons["editor-cancel"].waitForExistence(timeout: 4) else { note("кн-редактор", nil, "не открылся"); return }
        preset(a, "editor-between-", "editor-between"); steps(a, "editor-between", "editor-between")
        for i in 0..<2 {
            let add = a.buttons["editor-add-MAIN"]; reveal(a, add); add.tap(); sleep(2)
            if i == 0 { let t = a.switches["pick-place"]; if t.exists { flip(a, t, "pick-place") } else { note("кн-pick-place", nil, "у учётки нет площадки") } }
            let p = picks(a).matching(NSPredicate(format: "NOT label CONTAINS 'на время'")).element(boundBy: i); _ = p.waitForExistence(timeout: 8); let l = p.label; p.tap(); sleep(1); note("кн-pick-x", !a.buttons["pick-place"].exists && texts(a).contains(String(l.split(separator: ",").first ?? "").prefix(12)), l)
        }
        dump(a, "f_editor"); steps(a, "ex-rest", "ex-rest"); steps(a, "ex-reps", "ex-reps")
        let s = a.steppers.matching(NSPredicate(format: "label BEGINSWITH 'Подходов'")).firstMatch; if reveal(a, s) { let b = s.label; s.buttons.element(boundBy: 1).tap(); sleep(1); note("кн-подходов +", s.label != b, "\(b) → \(s.label)") } else { note("кн-подходов +", nil, "нет") }
        let e = a.buttons.matching(NSPredicate(format: "label IN {'Править','Изменить','Edit'}")).allElementsBoundByIndex.last; e?.tap(); sleep(1); reorder(a, "редактор: перетащить")
        a.buttons["editor-cancel"].tap(); sleep(1); let y = label(a, "Выйти без сохранения"); if y.exists { y.tap() } else { dump(a, "f_cancel") }
    }

    func testF2PlanEditor() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); pick(a, format: "Круговая"); begin(a); if a.buttons["next"].exists { a.buttons["next"].tap(); sleep(1) }
        a.buttons["pause-bottom"].tap(); sleep(1); note("кн-pause-bottom", a.buttons["resume"].exists, ""); let j = a.buttons["workout-log-open"]; if reveal(a, j) { j.tap(); sleep(2); note("кн-журнал", a.staticTexts["Старт тренировки"].exists, String(screenText(a).suffix(120))); a.swipeDown(velocity: .fast); sleep(1) }
        if a.buttons["resume"].exists { a.buttons["resume"].tap(); sleep(1) }; let ed = a.buttons["edit-plan"]; reveal(a, ed); ed.tap(); sleep(2)
        preset(a, "pe-global-", "pe-global-rest"); steps(a, "pe-global-rest", "pe-global-rest"); preset(a, "pe-cycle-", "pe-cycle-rest"); steps(a, "pe-cycle-rest", "pe-cycle-rest"); dump(a, "f_pe")
        dump(a, "f_pe2"); let d = a.buttons["pe-remove-current"].exists ? a.buttons["pe-remove-current"] : by(a, "pe-del").firstMatch; if reveal(a, d) { d.tap(); sleep(1); let k = label(a, "Оставить записанное"); note("кн-Оставить записанное", k.exists ? true : nil, "вопрос=\(k.exists)"); if k.exists { k.tap(); sleep(1) } }
        if a.buttons["pe-done"].exists { a.buttons["pe-done"].tap(); sleep(1) }; quit(a)
    }

    func testF3Player() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); pick(a, format: "Круговая"); begin(a)
        let t = a.staticTexts["step"]; t.tap(); sleep(2); let c = a.buttons["ex-info-done"]; note("кн-название → описание", c.waitForExistence(timeout: 4), ""); if c.exists { c.tap(); sleep(2) }
        note("после описания идёт дальше", !a.buttons["resume"].exists, "")
        dump(a, "f_play"); let secs = a.staticTexts.matching(NSPredicate(format: "label MATCHES '-?[0-9]+ с'")).firstMatch, tl = secs.exists ? secs : a.staticTexts["reps"]
        for id in ["time-minus", "time-plus", "adjust-minus", "adjust-plus"] where a.buttons[id].exists { let b = tl.exists ? tl.label : "?"; a.buttons[id].tap(); usleep(400_000); let now = tl.exists ? tl.label : "?"; note("кн-\(id)", now == "?" ? nil : now != b, "\(b) → \(now)") }
        let r = a.staticTexts["reps"]; if r.exists { r.tap(); sleep(1); a.typeText("23"); let g = label(a, "Готово"); if g.exists { g.tap() }; sleep(1); note("кн-число вписать", any(a, "reps").label == "23", any(a, "reps").label) }
        a.buttons["next"].tap(); sleep(1); let v = a.staticTexts["rest-value"]
        if v.exists { let b0 = Int(v.label) ?? 0; a.buttons["rest-plus"].tap(); usleep(500_000); let b1 = Int(v.label) ?? 0; a.buttons["rest-minus"].tap(); usleep(500_000); let b2 = Int(v.label) ?? 0; note("кн-отдых ±15", b1 > b0 + 8 && b2 < b1 - 8, "\(b0) → \(b1) → \(b2)") }
        // Свернули и убили приложение: брошенную тренировку можно записать, не заходя в плеер.
        a.buttons["pause"].tap(); sleep(1); let m = a.buttons["minimize"]; reveal(a, m); m.tap(); sleep(1); a.terminate(); a.launch(); sleep(5); dump(a, "f_stale")
        let s = a.buttons["stale-save"]; if s.waitForExistence(timeout: 6) { s.tap(); sleep(3); note("кн-stale-save", !s.exists, "\(a.buttons["done"].exists ? "показан итог" : String(screenText(a).prefix(80)))"); if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap() } } else { note("кн-stale-save", nil, "полоски нет"); if playing(a) { quit(a) } }
    }

    /// Начать и оставить; журнал снаружи состаривается на 6 часов, потом testF8Stale.
    func testF8Leave() { let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(2) }
    func testF8Stale() {
        continueAfterFailure = true
        let a = app(); let s = a.buttons["stale-save"]
        guard s.waitForExistence(timeout: 15) else { dump(a, "f_stale"); note("кн-stale-save", nil, "полоски нет"); return }
        s.tap(); sleep(4); note("кн-stale-save", !s.exists, a.buttons["done"].exists ? "показан итог" : ""); if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap() }
    }

    /// Набор: перетащить строку ровно на соседнюю; поле совета у своего упражнения.
    func testF9Reorder() {
        continueAfterFailure = true
        let a = enter(); let n = a.buttons["nav-routines"]; reveal(a, n); n.tap(); sleep(2); a.buttons["practice-warmup"].tap(); sleep(2); a.buttons["rb-open"].tap(); sleep(2); fill(a, "rb-name", "Мой набор"); a.typeText("\n")
        for i in 0..<2 { let b = a.buttons["rb-add"]; reveal(a, b); b.tap(); sleep(2); let p = picks(a).element(boundBy: i); _ = p.waitForExistence(timeout: 6); p.tap(); sleep(1) }
        if let e = a.buttons.matching(NSPredicate(format: "label IN {'Изменить','Edit'}")).allElementsBoundByIndex.first(where: { $0.isHittable && $0.frame.minY > 700 }) { e.tap(); sleep(2) }
        let q = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'")); func order() -> [String] { a.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'rb-item-'")).allElementsBoundByIndex.map { (y: $0.frame.minY, n: $0.label) }.sorted { $0.y < $1.y }.map(\.n) }
        _ = q.element(boundBy: 1).waitForExistence(timeout: 5); let before = order(); guard before.count > 1 else { note("кн-набор: перетащить", nil, "ручек \(before.count)"); dump(a, "f_rb9"); return }
        q.element(boundBy: 1).press(forDuration: 1.0, thenDragTo: q.element(boundBy: 0)); sleep(2); dump(a, "f_rb9")
        let after = order(); note("кн-набор: перетащить", after != before, "\(before) → \(after)")
    }
    func testF9Tips() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-exercises"].tap(); sleep(3); a.buttons["ex-add"].tap(); sleep(2)
        let f = a.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Совет тренера'")).firstMatch
        for _ in 0..<6 where !(f.exists && f.isHittable) { a.swipeUp(); sleep(1) }
        guard f.exists, f.isHittable else { note("кн-поле «Совет тренера»", nil, "не найдено"); return }
        f.tap(); f.typeText("Dyshat"); sleep(1); note("кн-поле «Совет тренера»", a.textFields.matching(NSPredicate(format: "value CONTAINS 'Dyshat'")).firstMatch.exists, "вписано")
    }

    /// «−10с / +10с» на подходе на повторы: шаг виден, даже с учётом идущих секунд.
    func testF10Time() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a)
        let t = a.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]+ с'")).firstMatch
        func v() -> Int { Int(t.label.filter(\.isNumber)) ?? -1 }
        guard t.waitForExistence(timeout: 5) else { note("кн-time ±10", nil, "отсчёта нет"); quit(a); return }
        let v0 = v(); a.buttons["time-plus"].tap(); a.buttons["time-plus"].tap(); sleep(1); let v1 = v(); a.buttons["time-minus"].tap(); sleep(1); let v2 = v()
        note("кн-time ±10", v1 > v0 + 8 && v2 < v1 - 7, "\(v0) → +20: \(v1) → −10: \(v2)"); quit(a)
    }

    /// T-63: набрали поиск и открыли карточку, не нажимая «Найти», — клавиатура не должна оставаться над карточкой.
    func testF11SearchKeyboard() {
        continueAfterFailure = true
        let a = enter(); if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap(); sleep(1) }
        let s = a.searchFields.firstMatch; _ = s.waitForExistence(timeout: 20); s.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4); s.typeText("Дьявольский"); sleep(2)
        let row = a.buttons[devil]; guard row.waitForExistence(timeout: 8) else { note("поиск-карточка", nil, "строки нет"); return }
        row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 10); sleep(2)
        let k = a.keyboards.firstMatch; note("поиск-клавиатура над карточкой", !k.exists, k.exists ? "клавиатура \(k.frame)" : "убрана")
        let f = a.buttons["card-format"]; reveal(a, f); note("поиск-меню формата", f.isHittable, "\(f.frame)"); dump(a, "f_kb")
    }

    /// Экран «Шаги»: новые числа на месте и помещаются по ширине.
    func testF12Steps() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); let row = a.buttons["profile-steps"]; reveal(a, row); row.tap(); sleep(4)
        for _ in 0..<4 {   // окно доступа к «Здоровью»
            var done = true
            for l in ["Turn On All", "Включить все", "Включить всё", "Allow", "Разрешить", "Continue", "Продолжить"] { let b = a.buttons[l].firstMatch; if b.exists, b.isHittable { b.tap(); sleep(3); done = false } }
            if done { break }
        }
        let w = a.windows.firstMatch.frame
        for id in ["steps-today", "steps-distance", "steps-kcal", "steps-floors"] { let e = a.staticTexts[id]; note("шаги-\(id)", e.waitForExistence(timeout: 6) && w.contains(e.frame), e.exists ? "\(e.label) \(e.frame)" : "нет") }
        dump(a, "f_steps")
    }

    func testF4Forms() {
        continueAfterFailure = true
        let a = enter(); if openProfile(a, "profile-edit") {
            fill(a, "edit-height", "181"); hide(a); let t = a.switches["Указать"]; if reveal(a, t) { if "\(t.value ?? "")" == "0" { t.switches.firstMatch.tap() }; sleep(1); note("кн-Указать дату", a.datePickers.firstMatch.exists, "") }
            let d = a.datePickers.firstMatch; if d.exists { d.buttons.firstMatch.tap(); sleep(1); let w = a.datePickers.count; dump(a, "f_date"); note("кн-дата рождения открывается", w > 1, "календарей \(w)"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.06)).tap(); sleep(1) }
            let ph = any(a, "edit-photo"); for _ in 0..<5 where !ph.isHittable { a.swipeDown() }; ph.tap(); sleep(4); dump(a, "f_photo"); let im = a.images.matching(NSPredicate(format: "label BEGINSWITH 'Фото' OR label BEGINSWITH 'Photo' OR identifier CONTAINS 'PXGGridLayout'")).allElementsBoundByIndex.first { $0.isHittable }
            if let im { im.tap(); sleep(3); note("кн-edit-photo", a.buttons["Убрать"].exists, "после выбора «Убрать»=\(a.buttons["Убрать"].exists)") } else { note("кн-edit-photo", nil, "снимков в галерее не видно") }
            if a.buttons["edit-save"].exists { a.buttons["edit-save"].tap(); sleep(4) }
            if openProfile(a, "profile-edit") { note("Профиль: рост сохранился", val(a, "edit-height") == "181", val(a, "edit-height")); a.buttons["edit-cancel"].tap(); sleep(1) }
        }
        if openProfile(a, "profile-body") {
            let t = a.switches["Указать"]; if reveal(a, t) { let b = "\(t.value ?? "")"; t.switches.firstMatch.tap(); sleep(1); note("кн-тело: Указать", "\(t.value ?? "")" != b, "\(b) → \(t.value ?? "")"); t.switches.firstMatch.tap(); sleep(1) }
            fill(a, "weight-new", "83.4"); let add = a.buttons["weight-add"]; add.tap(); sleep(3); for _ in 0..<3 { a.coordinate(withNormalizedOffset: .init(dx: 0.97, dy: 0.5)).press(forDuration: 0.03, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.97, dy: 0.15))); sleep(1) }; let row = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '83' AND label ENDSWITH ' кг'")).firstMatch
            if reveal(a, row) { row.swipeLeft(); sleep(1); let d = label(a, "Удалить"); if d.exists { d.tap(); sleep(1); let q = a.sheets.firstMatch.exists || a.alerts.firstMatch.exists; let ok = label(a, "Удалить"); if ok.exists { ok.tap(); sleep(2) }; note("кн-вес: смахнуть и удалить", q && !row.exists, "вопрос=\(q), запись осталась=\(row.exists)") } else { note("кн-вес: смахнуть и удалить", false, "кнопки нет") } } else { dump(a, "f_body"); note("кн-вес: смахнуть и удалить", nil, "записи не видно") }
            if a.buttons["body-close"].exists { a.buttons["body-close"].tap(); sleep(1) }
        }
        if openProfile(a, "integration-devices") { a.buttons["device-add"].tap(); sleep(1); let sg = a.segmentedControls.firstMatch.buttons; if sg.count > 1 { sg.element(boundBy: 1).tap(); sleep(1); note("кн-device-type", sg.element(boundBy: 1).isSelected, sg.element(boundBy: 1).label) }
            let br = a.buttons["Withings"]; if br.waitForExistence(timeout: 3) { br.tap(); sleep(1); note("кн-марка устройства", val(a, "device-name") == "Withings", val(a, "device-name")) } else { note("кн-марка устройства", nil, "кнопки нет") } }
    }

    func testF5Onboarding() {
        continueAfterFailure = true
        let a = enter(); guard openProfile(a, "profile-onboarding") else { note("анкета", nil, "не открылась"); return }
        var back = false, opt = false, date = false
        for _ in 0..<25 {
            if any(a, "onb-result").exists || (back && opt && date) { break }
            let title = any(a, "onb-title").label
            let o = by(a, "onb-opt-").element(boundBy: 1); if o.exists { let was = o.isSelected; o.tap(); usleep(400_000); if !opt { opt = true; note("кн-onb-opt", o.isSelected != was || o.isSelected, "\(o.label.prefix(40))") } }
            let n = a.textFields["onb-number"]; if n.exists { n.tap(); n.typeText(title.lowercased().contains("рост") ? "180" : "80") }
            let d = any(a, "onb-date"); if d.exists { let w = a.pickerWheels.element(boundBy: 2); let b = "\(w.value ?? "")"; w.swipeDown(); sleep(1); date = true; note("кн-onb-date", "\(w.value ?? "")" != b, "\(b) → \(w.value ?? "")") }
            guard a.buttons["onb-next"].isEnabled else { note("анкета", nil, "«Далее» не включилась: \(title)"); break }
            a.buttons["onb-next"].tap(); sleep(1)
            if !back, a.buttons["onb-back"].exists { a.buttons["onb-back"].tap(); sleep(1); note("кн-onb-back", any(a, "onb-title").label == title, title); back = true; a.buttons["onb-next"].tap(); sleep(1) }
        }
        if !date { note("кн-onb-date", nil, "вопроса с датой не было") }
    }

    func testF6Lists() {
        continueAfterFailure = true
        var a = enter(); let n = a.buttons["nav-routines"]; reveal(a, n); n.tap(); sleep(2); a.buttons["practice-warmup"].tap(); sleep(2); a.buttons["rb-open"].tap(); sleep(2); fill(a, "rb-name", "Мой набор"); a.typeText("\n")
        for i in 0..<3 { let b = a.buttons["rb-add"]; reveal(a, b); b.tap(); sleep(2); let p = picks(a).element(boundBy: i); _ = p.waitForExistence(timeout: 6); p.tap(); sleep(1) }
        sleep(1); if let edit = a.buttons.matching(NSPredicate(format: "label IN {'Править','Изменить','Edit'}")).allElementsBoundByIndex.first(where: { $0.isHittable && $0.frame.minY > 700 }) { edit.tap(); sleep(1) }; dump(a, "f_rb"); reorder(a, "набор: перетащить"); let ready = a.buttons.matching(NSPredicate(format: "label IN {'Готово','Done'}")).firstMatch; if ready.exists { ready.tap(); sleep(1) }
        let was = a.steppers.count + 0; let s = a.steppers.firstMatch; reveal(a, s); let cell = a.cells.containing(.stepper, identifier: nil).firstMatch
        let minus = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Удалить' OR label BEGINSWITH 'Убрать' OR label BEGINSWITH 'Remove'")).allElementsBoundByIndex.first { $0.isHittable }
        if let minus { minus.tap() } else { cell.swipeLeft() }; sleep(1); let d = label(a, "Удалить"); if d.exists { d.tap(); sleep(1) }; note("кн-набор: удалить строку", a.steppers.count < was, "\(was) → \(a.steppers.count)")
        a = relaunch(); a.buttons["workout-add"].tap(); let v = a.buttons["workout-volume"]; _ = v.waitForExistence(timeout: 4); v.tap(); sleep(2)
        if a.buttons["vol-drop"].exists { a.buttons["vol-drop"].tap(); sleep(1); a.buttons["vol-drop-ok"].firstMatch.tap(); sleep(1) }
        a.buttons["vol-pick"].tap(); sleep(3); by(a, "vol-ex-").firstMatch.tap(); sleep(1); let st = a.buttons["vol-start"]; reveal(a, st); st.tap(); sleep(1)
        for q in ["15", "12"] { fill(a, "vol-draft", q); a.buttons["vol-add"].tap(); sleep(1) }; hide(a); dump(a, "f_vol")
        let row = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Подход' AND label CONTAINS '—'")).firstMatch; let k = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Подход' AND label CONTAINS '—'"))
        let stat = a.staticTexts["vol-stat"], c0 = stat.label.components(separatedBy: " · ").dropFirst().first ?? ""; if row.exists { row.swipeLeft(); sleep(1); dump(a, "f_vol2"); let x = label(a, "Удалить подход"); if x.exists, x.isHittable { x.tap(); sleep(1) }; let c1 = stat.label.components(separatedBy: " · ").dropFirst().first ?? ""; note("кн-сумма: удалить подход", c0 != c1, "\(c0) → \(c1)") } else { note("кн-сумма: удалить подход", nil, "строки нет") }
        let sv = a.buttons["vol-save"]; if reveal(a, sv) { sv.tap(); sleep(4); note("кн-сумма: записать", !sv.exists, "записано=\(a.buttons["vol-saved"].exists)") }
    }

    func testF7Exercise() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-exercises"].tap(); sleep(3); dump(a, "f_ex"); let c = by(a, "ex-card-").firstMatch.exists ? by(a, "ex-card-").firstMatch : by(a, "ex-").element(boundBy: 6); let b = texts(a); if c.exists, reveal(a, c) { c.tap(); sleep(2); note("кн-упражнение: раскрыть", texts(a) != b, c.label) }
        for _ in 0..<4 where !a.buttons["ex-add"].isHittable { a.swipeDown() }; a.buttons["ex-add"].tap(); sleep(2)
        a.buttons["new-ex-save"].tap(); sleep(2); reveal(a, any(a, "new-ex-error")); note("кн-своё упражнение без названия", any(a, "new-ex-error").exists || a.buttons["new-ex-save"].exists, any(a, "new-ex-error").exists ? any(a, "new-ex-error").label : "ошибки не видно")
        let name = "Проверка \(Int(Date().timeIntervalSince1970) % 100000)"; for _ in 0..<5 where !a.textFields["new-ex-name"].isHittable { a.swipeDown() }; fill(a, "new-ex-name", name); a.typeText("\n")
        func ph(_ p: String) -> XCUIElement { a.descendants(matching: .any).matching(NSPredicate(format: "(elementType == 49 OR elementType == 52) AND (placeholderValue == %@ OR label == %@)", p, p)).firstMatch }
        a.swipeUp(); sleep(1); dump(a, "f_newex"); a.swipeDown(); sleep(1)
        for (p, t) in [("Повторений по умолчанию", "12"), ("Как выполнять", "Ровно"), ("Совет тренера (необязательно)", "Дышать")] { let f = ph(p); if reveal(a, f) { let w = "\(f.value ?? "")"; f.tap(); f.typeText(t); sleep(1); let now = a.descendants(matching: .any).matching(NSPredicate(format: "value CONTAINS %@", t)).firstMatch.exists; note("кн-поле «\(p)»", now, "\(w) → вписано «\(t)»: \(now)") } else { note("кн-поле «\(p)»", nil, "не найдено") } }
        let tt = a.buttons["new-type-TIME"]; if reveal(a, tt) { tt.tap(); sleep(1); let f = ph("Секунд по умолчанию"); note("кн-new-type-TIME", f.exists, "поле секунд=\(f.exists)"); if f.exists { let w = "\(f.value ?? "")"; f.tap(); f.typeText("5"); note("кн-поле «Секунд по умолчанию»", "\(f.value ?? "")" != w, "\(w) → \(f.value ?? "")") } }
        let s = a.steppers.firstMatch; if reveal(a, s) { let w = s.label; s.buttons.element(boundBy: 1).tap(); sleep(1); note("кн-сложность", s.label != w, "\(w) → \(s.label)") }
        a.buttons["new-ex-save"].tap(); sleep(4); note("своё упражнение создано", !a.buttons["new-ex-save"].exists, any(a, "new-ex-error").exists ? any(a, "new-ex-error").label : "")
    }
}

/// Вес снаряда: телефон и часы вместе; вторая половина — WatchTests/AuditPairWatch.testWatchWeight.
extension AuditPair {
    func testPhoneWeight() {
        continueAfterFailure = true
        let a = h.enter(); h.find(a, "Жиронда"); let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label BEGINSWITH 'Жиронда 8×8: руки'")).firstMatch
        guard row.waitForExistence(timeout: 8) else { h.note("вес-пара", nil, "тренировки нет"); return }; row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 8); h.begin(a)
        let w = a.buttons["weight"]; guard w.waitForExistence(timeout: 8) else { h.note("вес-пара", nil, "на телефоне веса нет: \(h.screenText(a).prefix(100))"); return }
        say(60, w.label); let p = hear(61, 150); sleep(3); h.note("вес с часов на телефоне", w.label == p, "часы: \(p); телефон: \(w.label)")
        let b = w.label; for _ in 0..<4 { a.buttons["weight-plus"].tap(); usleep(300_000) }; sleep(3); h.note("вес + на телефоне", w.label != b, "\(b) → \(w.label)"); say(62, w.label)
        let q = hear(63, 90); sleep(3); let d = a.staticTexts["rest-elapsed"].exists || !w.exists; h.note("подход с часов виден на телефоне", d, q); say(64, "ок"); _ = hear(65, 120); sleep(4)
        if a.buttons["done"].exists { h.note("вес в итоге на телефоне", h.texts(a).contains(" кг"), String(h.screenText(a).suffix(200))); sleep(8); h.note("«Готово» с часов закрывает итог на телефоне", !a.buttons["done"].exists, "") } else { h.quit(a) }
    }
}
