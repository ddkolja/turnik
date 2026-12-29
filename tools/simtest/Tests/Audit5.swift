import XCTest

/// Пятая группа: остаток элементов, которых не касался ни один тест.
extension Audit {
    func label(_ a: XCUIApplication, _ t: String) -> XCUIElement {
        let q = a.buttons.matching(NSPredicate(format: "label == %@", t)); return q.allElementsBoundByIndex.last { $0.isHittable } ?? q.firstMatch
    }
    /// Переключатель туда и обратно: нажимать надо сам рычажок, а не подпись.
    func flip(_ a: XCUIApplication, _ e: XCUIElement, _ id: String) {
        _ = e.waitForExistence(timeout: 2); guard reveal(a, e) else { note("кн-\(id)", nil, "не найден"); return }
        func v() -> String { "\(e.value ?? "")" }
        func hit() { let k = e.switches.firstMatch; if k.exists, k.isHittable { k.tap() } else { e.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap() }; sleep(1) }
        let b = v(); hit(); let c = v(); if a.alerts.firstMatch.exists { a.alerts.buttons.firstMatch.tap(); sleep(1) }; hit(); note("кн-\(id)", b != c, "\(b) → \(c) → \(v())")
    }
    /// Открыть вопрос и отказаться: всё должно остаться как было.
    func refuse(_ a: XCUIApplication, _ e: XCUIElement, _ id: String, cancel: String = "Отмена") {
        _ = e.waitForExistence(timeout: 2); guard reveal(a, e) else { note("кн-\(id)", nil, "не найдена"); return }
        e.tap(); sleep(1); let c = label(a, cancel); let asked = c.exists
        if asked, c.isHittable { c.tap() } else if asked { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.05)).tap() }
        sleep(1); note("кн-\(id)-\(cancel)", asked ? e.exists : nil, asked ? "вопрос с «\(cancel)», после отказа всё на месте=\(e.exists)" : "вопроса с «\(cancel)» нет")
    }
    func seconds(_ a: XCUIApplication, _ id: String, _ v: String) {
        let f = a.textFields.matching(identifier: id).firstMatch; guard f.waitForExistence(timeout: 3), reveal(a, f) else { note("кн-\(id)", nil, "поля нет"); return }
        f.tap(); let old = f.value as? String ?? ""; f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 1) + v)
        let d = a.buttons["seconds-done"].firstMatch; if d.exists, d.isHittable { d.tap() }; sleep(1); note("кн-\(id)", (f.value as? String ?? "").contains(v), "\(old) → \(f.value as? String ?? "")")
    }

    func test70Player() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a)
        press(a, a.buttons["player-settings"], "player-settings"); for id in ["snd-master", "snd-notes", "snd-voice", "snd-names", "snd-rest", "snd-signals"] { flip(a, a.switches[id], id) }
        seconds(a, "snd-siderest", "5"); seconds(a, "snd-siderest", "0"); let s = a.sliders.firstMatch; if s.exists { reveal(a, s); let b = "\(s.value ?? "")"; s.adjust(toNormalizedSliderPosition: 0.3); note("кн-громкость", "\(s.value ?? "")" != b, "\(b) → \(s.value ?? "")") }
        press(a, any(a, "snd-quiet"), "snd-quiet"); if a.buttons["BackButton"].exists { a.buttons["BackButton"].tap(); sleep(1) }; press(a, a.buttons["snd-done"], "snd-done")
        press(a, a.buttons["ex-text"], "ex-text"); for c in ["Закрыть", "Готово"] where label(a, c).exists && label(a, c).isHittable { label(a, c).tap(); sleep(1); break }
        if a.buttons["resume"].exists { note("Описание ставит паузу и не снимает", false, "после закрытия описания экран паузы"); a.buttons["resume"].tap(); sleep(1) }
        if a.buttons["weight-add"].exists { press(a, a.buttons["weight-add"], "weight-add"); dump(a, "weight") } else { note("кн-weight-add", nil, "у этого упражнения веса нет") }
        a.buttons["pause"].tap(); sleep(1); refuse(a, a.buttons["finish"], "finish"); refuse(a, a.buttons["discard"], "discard"); dump(a, "pause5"); a.buttons["resume"].tap(); sleep(1); quit(a)
    }
    func test71PlanDialogs() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(2); if a.buttons["next"].exists { a.buttons["next"].tap(); sleep(2) }
        a.buttons["edit-plan"].tap(); sleep(2); dump(a, "pe5"); let one = by(a, "pe-item-").firstMatch
        if reveal(a, one) { let id = String(one.identifier.dropFirst("pe-item-".count)); press(a, a.buttons["pe-down-\(id)"], "pe-down-x"); press(a, a.buttons["pe-up-\(id)"], "pe-up-x"); press(a, one, "pe-item-x", wait: 2); if a.buttons["ee-done"].exists { a.buttons["ee-done"].tap(); sleep(1) }
            let n = by(a, "pe-item-").count; reveal(a, one); one.swipeLeft(); sleep(1); let r = label(a, "Убрать"); if r.exists, r.isHittable { r.tap(); sleep(1) }; dump(a, "pe-removed")
            for id in ["pe-remove-recorded"] where a.buttons[id].exists { note("кн-pe-remove-recorded", true, "спросило про записанное"); let k = label(a, "Оставить записанное"); if k.exists { k.tap(); sleep(1); note("кн-Оставить записанное", true, "вопрос закрылся") } }
            note("кн-смахнуть и убрать", by(a, "pe-item-").count < n, "было \(n), стало \(by(a, "pe-item-").count)") } else { note("кн-pe-item", nil, "нет строк упражнений: \(texts(a).suffix(200))") }
        seconds(a, "pe-global-rest", "25"); seconds(a, "pe-cycle-rest", "55"); press(a, a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pe-global-' AND identifier != 'pe-global-rest'")).firstMatch, "pe-global-x")
        step(a, "pe-rounds"); refuse(a, a.buttons["pe-restore"], "pe-restore"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.9)).tap(); sleep(1); a.buttons["pe-cancel"].tap(); sleep(1); let asks = a.buttons["pe-cancel-ok"].firstMatch.exists; note("крестик спрашивает", asks, "вопрос об отмене правок=\(asks)"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.9)).tap(); sleep(1)   // на iOS 26 «Продолжить» — нажатие мимо окна
        a.buttons["pe-cancel"].tap(); sleep(1); let ok = a.buttons["pe-cancel-ok"].firstMatch; if ok.exists { ok.tap(); sleep(2); note("А6-отменить правки", !a.buttons["pe-cancel"].exists, "после «Отменить правки» окно закрыто") }
        quit(a)
    }
    func test72EditorFields() {
        continueAfterFailure = true
        let a = enter(); a.buttons["workout-add"].tap(); let c = a.buttons["workout-new"]; _ = c.waitForExistence(timeout: 4); c.tap(); _ = a.textFields["editor-name"].waitForExistence(timeout: 10); fill(a, "editor-name", "Поля \(Int(Date().timeIntervalSince1970) % 10000)"); a.typeText("\n")
        let add = a.buttons["editor-add-MAIN"]; reveal(a, add); add.tap(); sleep(3); let x = label(a, "Закрыть"); note("кн-выбор-Закрыть", x.exists, "кнопка есть=\(x.exists)"); if x.exists { x.tap(); sleep(1) }
        reveal(a, add); add.tap(); sleep(3); let p = picks(a).element(boundBy: 0); if p.waitForExistence(timeout: 8) { p.tap() }; sleep(1); reveal(a, add); add.tap(); sleep(3); let q = picks(a).element(boundBy: 2); if q.waitForExistence(timeout: 8) { q.tap() }; sleep(1); dump(a, "editor5")
        seconds(a, "editor-cycle-rest", "75"); seconds(a, "editor-between", "20"); seconds(a, "ex-rest", "35"); for i in 1..<min(4, max(1, a.steppers.count)) { let s = a.steppers.element(boundBy: i); if s.exists, reveal(a, s) { let b = texts(a); s.buttons.element(boundBy: 1).tap(); sleep(1); note("кн-редактор-счётчик-\(i)", texts(a) != b, "\(s.label) \(s.value ?? "")") } }
        let f = a.buttons["editor-format"]; if reveal(a, f) { f.tap(); sleep(1); let o = label(a, "По подходам"); let o2 = o.exists ? o : label(a, "Подходы"); let had = o2.exists; if had { o2.tap(); sleep(1) }; note("кн-editor-format", had, "формат: \(f.label) \(f.value ?? "")"); note("Редактор: «Кругов» у подходов", !a.steppers["editor-cycles"].exists, "счётчик кругов виден=\(a.steppers["editor-cycles"].exists)") } else { note("кн-editor-format", nil, "не найден") }
        let cancel = label(a, "Отмена"); if cancel.exists { cancel.tap(); let s = asked(a); note("Редактор: «Отмена» с вопросом", s, s ? "спросило" : "всё введённое пропало молча") }
    }
    func test73List() {
        continueAfterFailure = true
        let a = enter(); find(a, "Дьявольский микс"); let r = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-mbw'")).firstMatch; _ = r.waitForExistence(timeout: 8)
        func shown() -> [String] { a.buttons.allElementsBoundByIndex.filter { $0.identifier.isEmpty && $0.isHittable }.map(\.label) }
        r.swipeRight(velocity: .slow); sleep(1); let l = shown(); note("Список: смахнуть вправо", nil, "\(l.suffix(4))"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.03)).tap(); sleep(1)
        r.swipeLeft(velocity: .slow); sleep(1); note("Список: смахнуть влево", nil, "\(shown().suffix(4))"); let h = a.buttons.matching(NSPredicate(format: "label CONTAINS 'збранн'")).allElementsBoundByIndex.first { $0.isHittable && $0.identifier.isEmpty }; if let h { let t = h.label; h.tap(); sleep(2); note("кн-смахнуть-избранное", true, "нажата «\(t)»") }
        _ = relaunch(); let chips = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cat-' OR identifier BEGINSWITH 'fmt-' OR identifier BEGINSWITH 'chip-'")); note("Список: чипы", nil, chips.allElementsBoundByIndex.prefix(8).map { "\($0.identifier)/\($0.label)" }.joined(separator: ", ")); dump(a, "list5")
        a.swipeDown(); sleep(3); note("кн-список потянуть", by(a, "workout-").count > 0, "после обновления строк \(by(a, "workout-").count)")
        card(a, reset: true); begin(a); a.buttons["pause"].tap(); sleep(1); let m = a.buttons["minimize"]; if m.exists { reveal(a, m); m.tap(); sleep(2); a.buttons["tab-workouts"].tap(); sleep(1); let t = a.buttons.matching(NSPredicate(format: "label CONTAINS 'Идёт тренировка' OR label CONTAINS 'Продолжить'")).firstMatch; note("кн-Идёт тренировка", t.exists, t.exists ? t.label : "карточки идущей нет"); if t.exists { t.tap(); sleep(2) } }; quit(a)
    }
    func test74Exercises() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-exercises"].tap(); sleep(3); dump(a, "exlist"); let e = by(a, "fav-").firstMatch; if e.exists { let b = e.label; e.tap(); sleep(2); note("кн-fav-x", e.label != b, "\(b) → \(e.label)") }
        let n = a.buttons.matching(NSPredicate(format: "identifier CONTAINS 'ex-new' OR identifier CONTAINS 'ex-add' OR label CONTAINS[c] 'своё упражнение'")).firstMatch
        if press(a, n, "своё упражнение", wait: 2) { dump(a, "exnew"); for (i, f) in a.textFields.allElementsBoundByIndex.enumerated() where f.isHittable { f.tap(); f.typeText(i < 2 ? "Проба" : "5"); note("кн-своё-поле-\(i)", !(f.value as? String ?? "").isEmpty, "\(f.placeholderValue ?? "") = \(f.value as? String ?? "")") }
            let c = label(a, "Отмена"); if c.exists { c.tap(); let q = asked(a); note("Своё упражнение: «Отмена» с вопросом", q, q ? "спросило" : "введённое пропало молча") } }
        _ = relaunch(); a.buttons["tab-diary"].tap(); sleep(2); let f = any(a, "diary-all-favorites"); if press(a, f, "diary-all-favorites", wait: 2) { let w = by(a, "favrow-").firstMatch; if w.exists { press(a, w, "favrow-x", wait: 2) } else { note("кн-favrow-x", nil, "избранных тренировок нет") } }
    }
    func test75Feed() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-feed"].tap(); sleep(3); dump(a, "feed5"); let v = a.textFields["feed-video"]; if !v.exists { let o = a.textViews.firstMatch.exists ? a.textViews.firstMatch : a.textFields.firstMatch; if o.exists { o.tap(); sleep(1) } }
        fill(a, "feed-video", "https://youtu.be/dQw4w9WgXcQ"); flip(a, a.switches["feed-friends"], "feed-friends"); a.swipeDown(); sleep(2)
        let m = by(a, "post-menu-").firstMatch; if press(a, m, "post-menu-x") { note("Лента: меню поста", nil, "пункты: \(["Удалить", "Пожаловаться", "Заблокировать", "Кто видит"].filter { label(a, $0).exists })"); a.coordinate(withNormalizedOffset: .init(dx: 0.1, dy: 0.95)).tap() }
    }
    func test76Settings() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2); refuse(a, a.buttons["profile-logout"], "profile-logout"); refuse(a, a.buttons["delete-account"], "delete-account")
        if openProfile(a, "profile-edit") { let t = a.switches.firstMatch; if t.exists { flip(a, t, "дата рождения") }; dump(a, "pedit"); let h = a.textFields["edit-height"]; note("кн-edit-height", nil, "поле роста в этом окне=\(h.exists)"); if a.buttons["edit-cancel"].exists { a.buttons["edit-cancel"].tap(); sleep(1) } }
        if openProfile(a, "integration-devices") { press(a, a.buttons["device-add"], "device-add"); dump(a, "devnew"); let c = label(a, "Отмена"); note("кн-устройство-Отмена", c.exists, "\(c.exists)"); if c.exists { c.tap(); sleep(1) }; if a.buttons["devices-done"].exists { a.buttons["devices-done"].tap(); sleep(1) } }
        if openProfile(a, "profile-gyms") { let e = by(a, "gym-edit-").firstMatch; if press(a, e, "gym-edit-x") { fill(a, "gym-search", "тур"); let c = label(a, "Отмена"); if c.exists { c.tap(); sleep(1); note("кн-площадка-Отмена", true, "окно закрылось") } }; if a.buttons["gyms-close"].exists { a.buttons["gyms-close"].tap(); sleep(1); note("кн-gyms-close", !a.buttons["gyms-close"].exists, "закрылось") } }
        flip(a, a.switches["publish-auto"], "publish-auto"); press(a, a.buttons["publish-default"], "publish-default"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.02)).tap(); sleep(1); flip(a, a.switches["reminder-on"], "reminder-on")
    }
    func test77SessionRest() {
        continueAfterFailure = true
        let a = enter(); a.buttons["tab-diary"].tap(); let rows = by(a, "history-open-"); guard rows.firstMatch.waitForExistence(timeout: 8) else { note("правка записи", nil, "дневник пуст"); return }
        for i in 0..<min(8, rows.count) { let x = rows.element(boundBy: i); reveal(a, x); x.tap(); sleep(2); if !texts(a).contains("Без упражнений") { break }; a.buttons["BackButton"].tap(); sleep(1) }
        let ed = a.buttons["session-edit"]; guard press(a, ed, "запись-изменить", wait: 2) else { return }; dump(a, "se5")
        note("кн-se-when", any(a, "se-when").exists ? true : nil, "дата видна=\(any(a, "se-when").exists)")
        if a.buttons["se-close"].exists { press(a, a.buttons["se-close"], "se-close") }
    }
    func test78Volume() {
        continueAfterFailure = true
        let a = enter(); a.buttons["workout-add"].tap(); let v = a.buttons["workout-volume"]; guard press(a, v, "Сумма", wait: 2) else { dump(a, "novolume"); return }
        press(a, a.buttons["vol-pick"], "vol-pick", wait: 2); let c = label(a, "Закрыть"); note("кн-сумма-выбор-Закрыть", c.exists, "\(c.exists)"); if c.exists { c.tap(); sleep(1) }; dump(a, "vol5")
        // «Начать» включается только после выбора упражнения
        a.buttons["vol-pick"].tap(); sleep(2); let one = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vol-ex-'")).firstMatch; if one.waitForExistence(timeout: 5) { one.tap(); sleep(1) }
        let go = a.buttons["vol-start"]; if go.waitForExistence(timeout: 4), go.isHittable, go.isEnabled { go.tap(); sleep(2); note("кн-vol-start", a.textFields["vol-draft"].exists, "поле подхода") } else { note("кн-vol-start", nil, "не нажать: есть=\(go.exists)") }; fill(a, "vol-draft", "15"); press(a, a.buttons["vol-add"], "vol-add"); let row = a.cells.containing(NSPredicate(format: "label CONTAINS '15'")).firstMatch
        if row.exists { row.swipeLeft(); sleep(1); let d = label(a, "Удалить подход"); let d2 = d.exists ? d : label(a, "Удалить"); if d2.exists { d2.tap(); sleep(1); note("кн-vol-удалить подход", true, "нажато") } else { note("кн-vol-удалить подход", nil, "кнопка при смахивании не найдена") } }
    }
    /// Владелец 29.12.2026: выбор «кто видит» только выбирает, пост уходит после «Готово».
    func testPublishOnDone() {
        let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(2); a.buttons["pause"].tap(); sleep(1); reveal(a, a.buttons["finish"]); a.buttons["finish"].tap(); sleep(1); label(a, "Завершить тренировку").tap()
        XCTAssertTrue(a.buttons["done"].waitForExistence(timeout: 10)); sleep(8)
        let sent = any(a, "publish-done")
        XCTAssertFalse(sent.exists, "пост ушёл до «Готово»")
        let only = a.segmentedControls["publish-visibility"].buttons["Только я"]; XCTAssertTrue(reveal(a, only)); only.tap(); sleep(6)
        XCTAssertTrue(only.isSelected, "выбор не запомнился")
        XCTAssertFalse(sent.exists, "касание переключателя отправило пост")
        a.buttons["done"].tap(); sleep(8)
        a.buttons["tab-diary"].tap(); sleep(3)
        let row = a.buttons.matching(NSPredicate(format: "label CONTAINS 'Дьявольский'")).firstMatch; XCTAssertTrue(reveal(a, row)); row.tap(); sleep(3)
        XCTAssertTrue(reveal(a, sent), "после «Готово» пост не ушёл")
        XCTAssertTrue(a.segmentedControls["publish-visibility"].buttons["Только я"].isSelected, "ушло не с той видимостью")
    }

    func test79Publish() {
        continueAfterFailure = true
        let a = enter(); card(a, reset: true); begin(a); a.buttons["next"].tap(); sleep(2); a.buttons["pause"].tap(); sleep(1); reveal(a, a.buttons["finish"]); a.buttons["finish"].tap(); sleep(1); label(a, "Завершить тренировку").tap(); _ = a.buttons["done"].waitForExistence(timeout: 10); sleep(3); dump(a, "sum5")
        press(a, a.buttons["summary-fav"], "summary-fav"); press(a, any(a, "summary-share"), "summary-share", wait: 2); let x = a.buttons.matching(NSPredicate(format: "identifier == 'header.closeButton' OR label IN {'Close','Закрыть'}")).firstMatch; if x.exists { x.tap() } else { a.swipeDown(velocity: .fast) }; sleep(1)
        // переключатель из трёх: нажать невыбранный вариант и проверить, что выбор переехал
        let only = a.segmentedControls["publish-visibility"].buttons["Только я"]; if reveal(a, only) { let was = only.isSelected; only.tap(); sleep(1); note("кн-publish-visibility", !was && only.isSelected, "было выбрано=\(was), стало=\(only.isSelected)") } else { note("кн-publish-visibility", nil, "не найдена на экране") }
        note("кн-publish-photo", any(a, "publish-photo").exists ? true : nil, "есть=\(any(a, "publish-photo").exists)")
        press(a, a.buttons["publish-now"], "publish-now", wait: 4); note("З7-публикация", nil, String(screenText(a).suffix(200))); if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap(); sleep(2) }
        a.buttons["tab-feed"].tap(); sleep(3); note("З7-в ленте", texts(a).contains("Дьявольский"), String(screenText(a).prefix(200)))
    }
    func test80Routines() {
        continueAfterFailure = true
        let a = enter(); let n = a.buttons["nav-routines"]; reveal(a, n); n.tap(); sleep(2); dump(a, "rout5"); let pr = any(a, by(a, "practice-").firstMatch.identifier); if pr.exists { press(a, pr, "practice-x", wait: 2) }
        press(a, a.buttons["rb-open"], "rb-open", wait: 2); fill(a, "rb-name", "Мой набор"); if a.keyboards.firstMatch.exists { a.typeText("\n") }; if press(a, a.buttons["rb-add"], "rb-add", wait: 3) { let p = picks(a).firstMatch; if p.waitForExistence(timeout: 6) { p.tap(); sleep(1); note("кн-набор-добавлено", a.steppers.count > 0, "счётчиков \(a.steppers.count)") } }
        let s = a.steppers.firstMatch; if s.exists { let b = texts(a); s.buttons.element(boundBy: 1).tap(); sleep(1); note("кн-rb-item-x", texts(a) != b, s.label) }; if press(a, a.buttons["rb-cancel"], "rb-cancel") { note("Набор: «Отмена» с вопросом", asked(a), "вопрос=\(asked(a))") }
        _ = relaunch(); reveal(a, n); n.tap(); sleep(2); let r = by(a, "routine-").firstMatch; if press(a, r, "routine-x", wait: 2) { press(a, by(a, "ritem-").firstMatch, "ritem-x", wait: 2); let c = label(a, "Закрыть"); note("кн-набор-описание-Закрыть", c.exists ? true : nil, "\(c.exists)"); if c.exists { c.tap(); sleep(1) }
            press(a, a.buttons["routine-start"], "routine-start", wait: 4); for _ in 0..<40 where a.buttons["next"].exists && !a.buttons["done"].exists { a.buttons["next"].tap(); usleep(700_000) }; _ = a.buttons["done"].waitForExistence(timeout: 8); note("З8-набор: время в итоге", !screenText(a).contains("0:00"), String(screenText(a).suffix(220))); if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap() } }
    }
}
