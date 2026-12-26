import XCTest

/// Условия сдачи этапа исправлений (план, «2А и 2Б»): те же шаги, что у человека.
extension Audit {
    private func setNumber(_ a: XCUIApplication, _ id: String, _ v: String) {
        let f = a.textFields[id]; _ = f.waitForExistence(timeout: 6); reveal(a, f); f.tap(); sleep(1); f.typeText(v); sleep(1)
    }
    private func swipeSheetDown(_ a: XCUIApplication) {
        let nav = a.navigationBars.element(boundBy: a.navigationBars.count - 1)
        nav.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)).press(forDuration: 0.1, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.98))); sleep(2)
    }
    private func fresh() -> XCUIApplication {
        let a = enter(); card(a)
        if a.buttons["card-reset"].waitForExistence(timeout: 2) { reveal(a, a.buttons["card-reset"]); a.buttons["card-reset"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label == 'Вернуть оригинал'")).allElementsBoundByIndex.last?.tap(); sleep(3) }
        return a
    }
    /// 1, 2: число, замена, порядок, отдых между кругами — окно смахнули, карточку закрыли, приложение убили.
    func testFix01EditsSurvive() {
        var a = fresh()
        let was = firstItem(a).label
        firstItem(a).tap(); setNumber(a, "ee-value", "50")
        note("склейка", a.textFields["ee-value"].value as? String == "50", "в поле \(a.textFields["ee-value"].value ?? "")")
        swipeSheetDown(a)
        note("сд2 смахнул", firstItem(a).label.contains("50"), "было «\(was)», стало «\(firstItem(a).label)»")
        reveal(a, a.textFields["card-cycle-rest"]); note("В10", a.textFields["card-cycle-rest"].value as? String == "120", "между кругами \(a.textFields["card-cycle-rest"].value ?? "")")
        let w = a.switches["card-warmup-toggle"]; reveal(a, w); let wasOn = w.value as? String; w.switches.firstMatch.tap(); sleep(1)
        let l1 = firstItem(a).label; sleep(1)
        note("сохранение видно", a.staticTexts["Сохранено"].exists || a.descendants(matching: .any)["card-save-state"].exists, "строка состояния")
        a.buttons["card-close"].tap(); sleep(1)
        a = relaunch(); card(a)
        note("сд1 после перезапуска", firstItem(a).label == l1, "«\(firstItem(a).label)»")
        let w2 = a.switches["card-warmup-toggle"]; reveal(a, w2); note("А1 разминка", w2.value as? String != wasOn, "было \(wasOn ?? ""), стало \(w2.value ?? "")")
        a.buttons["card-close"].tap()
    }
    /// 3: «По подходам», 300, список показывает подходы.
    func testFix02Volume() {
        var a = fresh()
        let seg = a.segmentedControls["card-by-sets"]; reveal(a, seg); seg.buttons["По подходам"].tap(); sleep(1)
        firstItem(a).tap(); setNumber(a, "ee-volume", "300"); a.buttons["ee-done"].tap(); sleep(2)
        note("сд3 карточка", firstItem(a).label.contains("300"), firstItem(a).label)
        a.buttons["card-close"].tap(); sleep(3)
        let row = a.buttons[devil]; note("сд3 список", row.label.contains("Подходы") && !row.label.contains("круг"), row.label)
        a = relaunch(); card(a); note("сд3 после перезапуска", firstItem(a).label.contains("300"), firstItem(a).label)
        a.buttons["card-start"].tap(); sleep(8); dump(a, "volume")
        note("сд3 плеер", a.staticTexts.matching(NSPredicate(format: "label CONTAINS '300'")).count > 0 || a.debugDescription.contains("300"), "\(a.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label))")
        quit(a)
    }
    /// 8: «Вернуть оригинал» возвращает всё; порядок виден без меню; копия открывается.
    func testFix03ResetOrderCopy() {
        let a = fresh()
        let was = firstItem(a).label
        let o = a.buttons["card-reorder"]; reveal(a, o); note("А1 порядок", o.isHittable, "кнопка в разделе")
        firstItem(a).tap(); setNumber(a, "ee-value", "33"); a.buttons["ee-done"].tap(); sleep(2)
        let r = a.buttons["card-reset"]; reveal(a, r); r.tap(); sleep(1)
        a.buttons.matching(NSPredicate(format: "label == 'Вернуть оригинал'")).allElementsBoundByIndex.last?.tap(); sleep(3)
        note("сд8 оригинал", firstItem(a).label == was && !r.exists, "было «\(was)», стало «\(firstItem(a).label)»")
        firstItem(a).tap(); setNumber(a, "ee-value", "44"); a.buttons["ee-done"].tap(); sleep(2)
        a.buttons["card-more"].tap(); sleep(1); a.buttons["card-copy"].tap(); sleep(5)
        let t = a.navigationBars.allElementsBoundByIndex.map(\.identifier)
        note("А13 копия", t.contains { $0.contains("копия") } && firstItem(a).label.contains("44"), "\(t) «\(firstItem(a).label)»")
        a.buttons["card-more"].tap(); sleep(1); if a.buttons["card-delete"].exists { a.buttons["card-delete"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label == 'Удалить тренировку'")).allElementsBoundByIndex.last?.tap(); sleep(2) }
    }
    /// 9: сделал 40 — завтра на карточке 40.
    func testFix04Remembered() {
        var a = fresh()
        let w = a.switches["card-warmup-toggle"]; reveal(a, w); if w.value as? String == "1" { w.switches.firstMatch.tap(); sleep(1) }
        let was = firstItem(a).label
        a.buttons["card-start"].tap()
        let next = a.buttons["next"]; _ = next.waitForExistence(timeout: 15); sleep(4); dump(a, "player")
        note("сд9 плеер", nil, "\(a.buttons.allElementsBoundByIndex.prefix(20).map { $0.identifier + "=" + $0.label })")
        if !a.buttons["reps-plus"].waitForExistence(timeout: 3) { next.tap(); _ = a.buttons["reps-plus"].waitForExistence(timeout: 15) }   // заставка
        _ = a.staticTexts["reps"].waitForExistence(timeout: 5)
        note("сд9 число правится", a.buttons["reps-plus"].exists, a.staticTexts["reps"].label)
        for _ in 0..<3 where a.buttons["reps-plus"].exists { a.buttons["reps-plus"].tap() }
        sleep(1); if next.exists { next.tap() }; sleep(2)
        a.buttons["pause"].tap(); sleep(2); let f = a.buttons["finish"]; reveal(a, f); f.tap(); sleep(1)
        a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Завершить'")).allElementsBoundByIndex.last?.tap(); sleep(6)
        if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap(); sleep(3) }
        a = relaunch(); card(a)
        note("сд9 карточка после занятия", firstItem(a).label != was, "было «\(was)», стало «\(firstItem(a).label)»")
        a.buttons["card-close"].tap()
    }
    /// 4, 5: порции 20+20+10 из 50; «Изменить» на подходе и на отдыхе; сделанное не пропадает.
    func testFix05SetsPlay() {
        let a = fresh()
        let seg = a.segmentedControls["card-by-sets"]; reveal(a, seg); seg.buttons["По подходам"].tap(); sleep(1)
        firstItem(a).tap(); setNumber(a, "ee-volume", "50"); a.buttons["ee-done"].tap(); sleep(1)
        let w = a.switches["card-warmup-toggle"]; reveal(a, w); if w.value as? String == "1" { w.switches.firstMatch.tap(); sleep(1) }
        a.buttons["card-start"].tap()
        let left = a.staticTexts["target-left"]; _ = left.waitForExistence(timeout: 25)
        func portion(_ n: String) { a.buttons["reps"].tap(); sleep(1); let f = a.alerts.textFields.firstMatch; f.tap(); f.typeText(n); a.alerts.buttons["Готово"].tap(); sleep(1); a.buttons["next"].tap(); sleep(2) }
        note("сд4 цель", left.label.contains("50"), left.label)
        portion("20"); note("сд4 после 20", left.label.contains("30"), left.label)
        a.buttons["sets-edit"].tap()
        let add = a.buttons["pe-add-current"]; note("А2 добавить на отдыхе", add.waitForExistence(timeout: 5), "кнопка на экране отдыха")
        let item = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pe-item-'")).firstMatch; reveal(a, item); let name0 = item.label
        item.tap(); setNumber(a, "ee-volume", "60"); a.buttons["ee-done"].tap(); sleep(1); a.buttons["pe-done"].tap(); sleep(1)
        note("сд5 объём на отдыхе", left.label.contains("40") && left.label.contains("60"), "\(name0) → \(left.label)")
        a.buttons["next"].tap(); sleep(1); portion("20"); a.buttons["next"].tap(); sleep(1)
        a.buttons["sets-edit"].tap(); let rep = a.buttons["pe-replace-current"]; _ = rep.waitForExistence(timeout: 5); rep.tap()
        let pick = picks(a).firstMatch; _ = pick.waitForExistence(timeout: 8); pick.tap(); sleep(2)
        note("сд5 замена на подходе", left.label.contains("20"), "\(a.staticTexts["step"].label): \(left.label)")
        portion("20"); a.buttons["next"].tap(); sleep(1)
        note("сд4 переход", !a.staticTexts["target-left"].label.contains("осталось 0"), "\(a.staticTexts["step"].label): \(left.label)")
        quit(a)
    }
    /// 7: поиск упражнения в выборе и в «Упражнениях».
    func testFix06Search() {
        let a = fresh(); firstItem(a).tap(); let r = a.buttons["ee-replace"]; _ = r.waitForExistence(timeout: 5); reveal(a, r); r.tap()
        let f = a.searchFields["Найти упражнение"].firstMatch; _ = f.waitForExistence(timeout: 8); sleep(2)
        for q in ["отжимания ганибала", "ганнила", "гонибала", "hannibal"] {
            f.tap(); f.typeText(q); sleep(1)
            let two = picks(a).allElementsBoundByIndex.prefix(2).map(\.label)
            note("сд7 выбор «\(q)»", two.count == 2 && two.allSatisfy { $0.contains("Ганнибала") || $0.contains("Hannibal") }, "\(two)")
            if f.buttons.firstMatch.exists { f.buttons.firstMatch.tap() }
        }
    }
    /// И1, И2: две правки одной кнопкой; закрытие спрашивает; фото — в сделанной тренировке.
    func testFix07SessionEdit() {
        let a = enter(); a.buttons["tab-diary"].firstMatch.tap(); sleep(3)
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history-open-'")).firstMatch
        if !row.waitForExistence(timeout: 6) { dump(a, "diary"); note("И1", nil, "запись не нашёл"); return }
        row.tap(); sleep(2)
        let photo = a.buttons["publish-photo"]; note("И2 фото", reveal(a, photo), "кнопка в сделанной тренировке")
        a.buttons["session-edit"].tap(); sleep(2)
        setNumber(a, "se-min", "77"); let k = a.textFields["se-kg-0"]; reveal(a, k); setNumber(a, "se-kg-0", "5")
        a.buttons["se-close"].tap(); sleep(1); note("И1 вопрос", a.buttons["unsaved-discard"].exists, "закрыл с правками")
        let stay = a.buttons["Продолжить правку"]; if stay.exists { stay.tap() } else { a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.1)).tap() }; sleep(1)
        a.buttons["se-save"].tap(); sleep(4); a.buttons["session-edit"].tap(); sleep(2)
        let min = a.textFields["se-min"].value as? String ?? "", kg = a.textFields["se-kg-0"]; reveal(a, kg)
        note("И1 обе правки", min == "77" && (kg.value as? String ?? "").contains("5"), "минут \(min), вес \(kg.value ?? "")")
    }
    /// 6: правка без сети не теряется. Сервер гасит и поднимает скрипт fix_offline.sh.
    func testFix08Offline() {
        func wait(_ f: String, _ sec: Int = 60) { for _ in 0..<sec where !FileManager.default.fileExists(atPath: f) { sleep(1) } }
        func mark(_ f: String) { FileManager.default.createFile(atPath: f, contents: nil) }
        var a = fresh()
        mark("/tmp/fix_off_ready"); wait("/tmp/fix_off_down")
        firstItem(a).tap(); setNumber(a, "ee-value", "27"); a.buttons["ee-done"].tap(); sleep(4)
        let st = a.descendants(matching: .any)["card-save-state"].firstMatch
        note("сд6 без сети видно", st.exists && st.isHittable && (st.label.contains("на телефоне") || st.label.contains("Не сохранено")), st.exists ? st.label : "строки нет")
        a.terminate(); mark("/tmp/fix_off_killed"); wait("/tmp/fix_off_up")
        a = relaunch(); sleep(4); card(a); sleep(2)
        note("сд6 после сети", firstItem(a).label.contains("27") && !a.buttons["card-save-retry"].exists, firstItem(a).label)
        a.buttons["card-close"].tap()
    }
    /// В13: бег считает вверх и сам не заканчивается. Описание снимает свою паузу.
    func testFix09RunAndInfo() {
        let a = enter(); find(a, "Усейн Болт")
        a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label CONTAINS 'Усейн Болт'")).firstMatch.tap()
        let w = a.switches["card-warmup-toggle"]; _ = w.waitForExistence(timeout: 8); reveal(a, w); if w.value as? String == "1" { w.switches.firstMatch.tap(); sleep(1) }
        a.buttons["card-start"].tap(); let next = a.buttons["next"]; _ = next.waitForExistence(timeout: 20); sleep(2)
        let v = a.staticTexts["reps"], step = a.staticTexts["step"]
        for _ in 0..<6 where !(v.exists && step.exists && step.label.lowercased() == "бег") { next.tap(); sleep(2) }
        let x = Int(v.label) ?? -1; sleep(4); let y = Int(v.label) ?? -1
        note("В13 счёт вверх", x >= 0 && y > x && !a.buttons["time-plus"].exists, "\(step.label): \(x) → \(y)")
        a.buttons["ex-info"].tap(); sleep(3)
        print("AUTH кнопки описания \(a.buttons.allElementsBoundByIndex.suffix(8).map { $0.identifier + "=" + $0.label })"); let c = a.buttons["Закрыть"].firstMatch; if c.exists { c.tap() } else { swipeSheetDown(a) }; sleep(4)
        note("описание снимает паузу", v.exists && (Int(v.label) ?? -1) > y && a.buttons["pause"].exists, "было \(y), стало \(v.exists ? v.label : "пауза")")
        next.tap(); sleep(2)
        a.buttons["pause"].tap(); sleep(1); note("В13 записано", nil, "\(a.staticTexts.allElementsBoundByIndex.prefix(16).map(\.label))"); quit(a)
    }
    /// Введённое не пропадает молча: ручная запись, свой набор, профиль.
    func testFix10Asks() {
        let a = enter(); a.buttons["tab-profile"].tap(); let e = a.buttons["profile-edit"]; _ = e.waitForExistence(timeout: 8); reveal(a, e); e.tap(); sleep(2)
        let n = a.textFields["edit-name"]; n.tap(); n.typeText("Z"); a.buttons["edit-cancel"].tap(); sleep(1)
        note("профиль спрашивает", a.buttons["unsaved-discard"].exists, "«Отмена» с правкой"); a.buttons["unsaved-discard"].firstMatch.tap(); sleep(1)
        reveal(a, e); e.tap(); sleep(2); a.buttons["edit-cancel"].tap(); sleep(1); note("профиль без правок закрывается", !a.textFields["edit-name"].exists, "без вопроса")
        a.buttons["tab-exercises"].tap(); let c = a.buttons["ex-complexes"]; _ = c.waitForExistence(timeout: 8); c.tap(); sleep(3)
        note("«Комплексы» открывают список", a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cx-'")).count > 0, "\(a.navigationBars.allElementsBoundByIndex.map(\.identifier))")
    }
    /// А1: заменить, добавить, убрать, переставить до старта — и всё на месте после перезапуска.
    func testFix11CardOps() {
        var a = fresh(); _ = firstItem(a)
        func list() -> [String] { reveal(a, items(a).firstMatch); return items(a).allElementsBoundByIndex.map(\.label) }
        func name(_ l: String) -> String { l.components(separatedBy: ",").first ?? l }
        let was = list()
        firstItem(a).tap(); let rep = a.buttons["ee-replace"]; _ = rep.waitForExistence(timeout: 5); reveal(a, rep); rep.tap()
        let p1 = picks(a).firstMatch; _ = p1.waitForExistence(timeout: 8); let n1 = name(p1.label); p1.tap(); sleep(2)
        var now = list(); note("А1 заменить", now.first.map(name) == n1 && now.count == was.count, "\(was.map(name)) → \(now.map(name))")
        let add = a.buttons["card-add"]; reveal(a, add); add.tap(); let p2 = picks(a).element(boundBy: 3); _ = p2.waitForExistence(timeout: 8); let n2 = name(p2.label); p2.tap(); sleep(2)
        now = list(); note("А1 добавить", now.last.map(name) == n2 && now.count == was.count + 1, "\(now.map(name))")
        let second = items(a).element(boundBy: 1), gone = name(second.label); reveal(a, second); second.tap()
        let rm = a.buttons["ee-remove"]; _ = rm.waitForExistence(timeout: 5); reveal(a, rm); rm.tap(); sleep(2)
        now = list(); note("А1 убрать", now.count == was.count && !now.map(name).contains(gone), "убрал «\(gone)»: \(now.map(name))")
        let o = a.buttons["card-reorder"]; reveal(a, o); o.tap(); sleep(1)
        let h = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Переместить' OR label BEGINSWITH 'Reorder' OR label BEGINSWITH 'Изменить порядок'"))
        if h.count > 1 { h.element(boundBy: h.count - 1).press(forDuration: 0.6, thenDragTo: h.element(boundBy: 0)); sleep(1) } else { dump(a, "reorder"); note("А1 ручки порядка", false, "\(h.count)") }
        o.tap(); sleep(1); let moved = list(); note("А1 переставить", moved.map(name) != now.map(name), "\(now.map(name)) → \(moved.map(name))")
        sleep(1); a = relaunch(); card(a); _ = firstItem(a); let after = list()
        note("сд1 всё после перезапуска", after == moved, "\(after)")
        a.buttons["card-start"].tap(); _ = a.buttons["edit-plan"].waitForExistence(timeout: 20)
        a.buttons["edit-plan"].tap(); sleep(3); let q = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pe-item-'")); reveal(a, q.element(boundBy: 0)); let plan = q.allElementsBoundByIndex.map(\.label)
        note("А1 в самой тренировке", moved.map(name).allSatisfy { n in plan.contains { $0.contains(n) } || a.staticTexts["step"].label.contains(n) }, "\(plan)")
        if a.buttons["pe-done"].exists { a.buttons["pe-done"].tap(); sleep(1) }; quit(a)
    }
    /// А13: копия «Жима» — у него упражнение без времени, раньше сервер отказывал.
    func testFix12CopyPress() {
        let a = enter(); find(a, "Жим")
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label BEGINSWITH 'Жим'")).firstMatch; _ = row.waitForExistence(timeout: 8); let l = row.label; row.tap(); _ = a.buttons["card-more"].waitForExistence(timeout: 8)
        a.buttons["card-more"].tap(); sleep(1); a.buttons["card-copy"].tap(); sleep(5)
        let t = a.navigationBars.allElementsBoundByIndex.map(\.identifier); note("А13 копия «Жима»", t.contains { $0.contains("копия") }, "\(l): \(t)")
        if t.contains(where: { $0.contains("копия") }) { a.buttons["card-more"].tap(); sleep(1); a.buttons["card-delete"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label == 'Удалить тренировку'")).allElementsBoundByIndex.last?.tap(); sleep(2) }
    }
    /// И3: законченную сегодня раньше срока продолжаем из дневника; запись остаётся одна, подходов в ней больше.
    func testFix13Continue() {
        var a = fresh()
        let w = a.switches["card-warmup-toggle"]; reveal(a, w); if w.value as? String == "1" { w.switches.firstMatch.tap(); sleep(1) }
        a.buttons["card-start"].tap()
        func set() { let n = a.buttons["next"]; _ = n.waitForExistence(timeout: 15); for _ in 0..<4 where !a.buttons["reps-plus"].exists { n.tap(); sleep(2) }; n.tap(); sleep(2) }
        func finish() {
            a.buttons["pause"].tap(); sleep(2); let f = a.buttons["finish"]; if !f.exists { dump(a, "fix13") }; reveal(a, f); f.tap(); sleep(1)
            a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Завершить'")).allElementsBoundByIndex.last?.tap(); sleep(6)
            if a.buttons["done"].exists { reveal(a, a.buttons["done"]); a.buttons["done"].tap(); sleep(3) }
        }
        func top() -> (String, [String]) {
            a.buttons["tab-diary"].firstMatch.tap(); sleep(3); let r = a.buttons["history-open-0"]; _ = r.waitForExistence(timeout: 8); r.tap(); sleep(2)
            let d = a.staticTexts["session-date"].label, x = a.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'session-ex-'")).allElementsBoundByIndex.map(\.label)
            return (d, x)
        }
        sleep(4); set(); finish(); a = relaunch()
        let one = top(), c = a.buttons["session-continue"]
        note("И3 кнопка", c.exists, "\(one)"); guard c.exists else { return }
        c.tap(); sleep(3); note("И3 плеер", a.buttons["pause"].exists, "после «Продолжить тренировку»")
        set(); finish(); a = relaunch()
        let two = top(); note("И3 одна запись", two.0 == one.0 && two.1 != one.1, "\(one) → \(two)")
        a.navigationBars.buttons.firstMatch.tap(); sleep(2); a.buttons["history-open-1"].tap(); sleep(2)
        note("И3 вторая не появилась", a.staticTexts["session-date"].label != one.0 && !a.buttons["session-continue"].exists, a.staticTexts["session-date"].label)
    }
    /// А6: «Отменить правки» возвращает то, что было при открытии, а не оригинал.
    func testFix14Undo() {
        var a = fresh(); let was = firstItem(a).label
        firstItem(a).tap(); setNumber(a, "ee-value", "41"); a.buttons["ee-done"].tap(); sleep(3)
        a.buttons["card-close"].tap(); sleep(1); card(a); let mine = firstItem(a).label
        firstItem(a).tap(); setNumber(a, "ee-value", "42"); a.buttons["ee-done"].tap(); sleep(2)
        let u = a.buttons["card-undo"]; reveal(a, u); u.tap(); sleep(3)
        note("А6 отмена", firstItem(a).label == mine && mine != was && !u.exists, "«\(was)» → «\(mine)» → 42 → «\(firstItem(a).label)»")
        a = relaunch(); card(a); note("А6 после перезапуска", firstItem(a).label == mine, firstItem(a).label)
        firstItem(a).tap(); setNumber(a, "ee-value", "43"); a.buttons["ee-done"].tap(); sleep(1); a.buttons["card-close"].tap(); sleep(1)
        a.buttons["filter-mine"].tap(); sleep(2); a = relaunch(); sleep(2)
        note("К4 «Мои» держится", a.buttons["workouts-reset-top"].exists, "после перезапуска"); if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap() }
    }
    /// «Начать» срабатывает сразу после ввода числа, с открытой клавиатурой.
    func testFix15StartWithKeyboard() {
        let a = fresh(); let r = a.textFields["card-rest"]; reveal(a, r); setNumber(a, "card-rest", "45")
        let kb = a.keyboards.firstMatch.exists, go = a.buttons["card-start"], f = go.exists ? go.frame : .zero, k = a.keyboards.firstMatch.exists ? a.keyboards.firstMatch.frame : .zero
        note("«Начать» не под клавиатурой", !go.exists, "пока открыта клавиатура"); a.buttons["seconds-done"].tap(); _ = go.waitForExistence(timeout: 4)
        go.tap(); let ok = a.buttons["pause"].waitForExistence(timeout: 12)
        note("начать с клавиатурой", ok && playing(a), "клавиатура=\(kb) кнопка=\(f) клавиатура=\(k)"); if !ok { dump(a, "start-kb") }; quit(a)
    }
    /// А1 через прокрутку: ввёл число, прокрутил список, нажал «Начать».
    func testFix16StartAfterScroll() {
        let a = fresh(); let r = a.textFields["card-rest"]; reveal(a, r); setNumber(a, "card-rest", "50")
        for _ in 0..<5 { a.coordinate(withNormalizedOffset: .init(dx: 0.97, dy: 0.45)).press(forDuration: 0.03, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.97, dy: 0.15))) }; sleep(1)
        note("добавить видно", a.buttons["card-add"].exists, "после ввода и прокрутки"); let go = a.buttons["card-start"], f = go.exists ? go.frame : .zero, k = a.keyboards.firstMatch.exists ? a.keyboards.firstMatch.frame : .zero
        go.tap(); let ok = a.buttons["pause"].waitForExistence(timeout: 12)
        note("начать после прокрутки", ok && playing(a), "кнопка=\(f) клавиатура=\(k)"); if !ok { dump(a, "start-scroll") }; quit(a)
    }
    /// Удаление последней строки не роняет приложение: своя тренировка и свой набор.
    func testFix17DeleteLast() {
        let a = enter()
        func add(_ id: String) { let b = a.buttons[id]; reveal(a, b); b.tap(); let p = picks(a).firstMatch; _ = p.waitForExistence(timeout: 8); p.tap(); sleep(2) }
        func del(_ e: XCUIElement) {
            reveal(a, e); let c = e.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.2)); c.press(forDuration: 0.05, thenDragTo: e.coordinate(withNormalizedOffset: .init(dx: 0.1, dy: 0.2))); sleep(1)
            let d = a.buttons.matching(NSPredicate(format: "label IN {'Delete','Удалить'}")).firstMatch; if d.waitForExistence(timeout: 3) { d.tap() }; sleep(3)
        }
        a.buttons["workout-add"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "identifier == 'workout-new'")).firstMatch.tap()
        guard a.textFields["editor-name"].waitForExistence(timeout: 6) else { dump(a, "editor17"); note("редактор", nil, "не открылся"); return }
        add("editor-add-MAIN"); let n1 = a.steppers.count + a.textFields.count; add("editor-add-MAIN"); let n2 = a.steppers.count + a.textFields.count
        dump(a, "editor17"); let t = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Отдых после'")); let last = t.element(boundBy: t.count - 1); del(last)
        note("удалить в своей тренировке", a.state == .runningForeground && a.steppers.count + a.textFields.count < max(n2, n1 + 1), "полей \(n1) → \(n2) → \(a.steppers.count + a.textFields.count), приложение живо=\(a.state == .runningForeground)")
    }
    func testFix18DeleteLastRoutine() {
        let b = enter(), a = b; let r = b.buttons["nav-routines"]; reveal(b, r); r.tap(); sleep(2)
        func add(_ id: String) { let x = a.buttons[id]; reveal(a, x); x.tap(); let p = picks(a).firstMatch; _ = p.waitForExistence(timeout: 8); p.tap(); sleep(2) }
        func del(_ e: XCUIElement) {
            reveal(a, e); e.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: 0.5)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.02, dy: e.frame.midY / a.frame.height))); sleep(1)
            let d = a.buttons.matching(NSPredicate(format: "label IN {'Delete','Удалить'}")).firstMatch; if d.waitForExistence(timeout: 3) { d.tap() }; sleep(3)
        }
        if !b.buttons["rb-open"].exists { let pr = b.descendants(matching: .any).matching(NSPredicate(format: "identifier LIKE[c] 'practice-warmup*'")).firstMatch; if pr.exists { reveal(b, pr); pr.tap(); sleep(2) } }
        if !b.buttons["rb-open"].exists { dump(b, "rb18") }; reveal(b, b.buttons["rb-open"]); b.buttons["rb-open"].tap(); sleep(2)
        add("rb-add"); add("rb-add"); let m = b.steppers.count; del(b.steppers.element(boundBy: m - 1))
        note("удалить в своём наборе", b.state == .runningForeground && b.steppers.count == m - 1, "строк \(m) → \(b.steppers.count)")
    }
    /// Г2: нажали на одну сторону — меняется только она, «−/+» меняют обе; в записи сумма.
    func testFix19Sides() {
        let a = enter(); let row = a.buttons["workout-prt-hsd"]; if !row.exists { find(a, "Дрилл на устойчивость таза") }
        _ = row.waitForExistence(timeout: 10); row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 10)
        if a.buttons["card-reset"].waitForExistence(timeout: 2) { reveal(a, a.buttons["card-reset"]); a.buttons["card-reset"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label == 'Вернуть оригинал'")).allElementsBoundByIndex.last?.tap(); sleep(3) }
        for id in ["card-warmup-toggle", "card-cooldown-toggle"] { let t = a.switches[id]; if t.exists || reveal(a, t), t.value as? String == "1" { t.switches.firstMatch.tap(); sleep(1) } }
        reveal(a, a.buttons["card-start"]); a.buttons["card-start"].tap()
        let l = a.buttons["side-left"], r = a.buttons["side-right"], reps = a.staticTexts["reps"]
        for _ in 0..<40 where !l.exists { usleep(700_000) }
        guard l.exists else { dump(a, "sides"); note("Г2", false, "сторон на экране нет"); quit(a); return }
        let was = "\(l.label) / \(r.label) = \(reps.label)"
        r.tap(); sleep(1); a.alerts.textFields.firstMatch.typeText("7"); a.alerts.buttons["Сохранить"].tap(); sleep(1)
        note("Г2 одна сторона", l.label == "10 левая" && r.label == "7 правая" && reps.label == "17", "\(was) → \(l.label) / \(r.label) = \(reps.label)")
        a.buttons["reps-plus"].tap(); sleep(2)
        note("Г2 плюс меняет обе", l.label == "11 левая" && r.label == "8 правая" && reps.label == "19", "\(l.label) / \(r.label) = \(reps.label)")
        a.buttons["next"].tap(); sleep(2); a.buttons["pause"].tap(); sleep(2)
        let e = a.buttons["done-edit-0"]; reveal(a, e)
        note("Г2 в записи сумма", e.value as? String == "19", "засчитано \(e.value ?? "нет")"); if e.value as? String != "19" { dump(a, "sides") }
        quit(a)
    }

    /// Л3, Л7, Ж6: тренировка на ноги берёт разминку на ноги, приседания в ней на повторы, каждое название звучит и не обрывается счётом.
    func testFix20LegsWarmupVoice() {
        let a = enter(); find(a, "Арнольд: ноги и пресс"); let row = a.buttons["workout-arnold-legs-abs"]
        if !row.waitForExistence(timeout: 10) { dump(a, "legs"); note("Л7", false, "нет в списке"); return }; row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 10)
        if a.buttons["card-reset"].waitForExistence(timeout: 2) { reveal(a, a.buttons["card-reset"]); a.buttons["card-reset"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label == 'Вернуть оригинал'")).allElementsBoundByIndex.last?.tap(); sleep(3) }
        for (id, want) in [("card-warmup-picker", "Для низа / ноги"), ("card-cooldown-picker", "Для низа")] {
            let p = a.descendants(matching: .any)[id]; reveal(a, p); let t = p.label + " " + ((p.value as? String) ?? "") + " " + p.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
            note("Л7 \(id)", t.contains(want), t)
        }
        let w = a.switches["card-warmup-toggle"]; reveal(a, w); if w.value as? String == "0" { w.switches.firstMatch.tap(); sleep(1) }
        reveal(a, a.buttons["card-start"]); a.buttons["card-start"].tap()
        let v = a.staticTexts["voice-note"], next = a.buttons["next"]; _ = v.waitForExistence(timeout: 15)
        var said: [String] = [], reps = 0
        let end = Date().addingTimeInterval(75)
        while Date() < end, said.count < 7 {
            let t = v.exists ? v.label : ""
            if !t.isEmpty, t != said.last { said.append(t); if a.staticTexts["reps"].exists { reps += 1 }; sleep(1); if next.exists { next.tap() } }
            usleep(200_000)
        }
        note("Ж6 названия в разминке", said.count >= 6 && said.allSatisfy { $0.contains("name/") }, said.joined(separator: " | "))
        if said.isEmpty { dump(a, "legs") }
        note("Л3 повторы в разминке", nil, "шагов на повторы: \(reps)")
        quit(a)
    }

    /// Л1: лесенка на карточке одной строкой, раскрывается в отдельные ступени, «Порядок» показывает все ступени.
    func testFix21Ladder() {
        let a = enter(); find(a, "300 греков"); let row = a.buttons["workout-wsu-pat-300"]
        guard row.waitForExistence(timeout: 10) else { note("Л1", false, "нет в списке"); return }
        row.tap(); _ = a.buttons["card-start"].waitForExistence(timeout: 10)
        let ladders = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card-ladder-'"))
        reveal(a, ladders.firstMatch)
        note("Л1 одной строкой", ladders.count == 3 && items(a).count == 0, "лесенок \(ladders.count), отдельных строк \(items(a).count): \(ladders.firstMatch.label)")
        ladders.firstMatch.tap(); sleep(1)
        note("Л1 раскрыта", items(a).count > 3, "видно ступеней \(items(a).count)")
        ladders.firstMatch.tap(); sleep(1)
        note("Л1 свёрнута", items(a).count == 0, "отдельных строк \(items(a).count)")
        reveal(a, a.buttons["card-reorder"]); a.buttons["card-reorder"].tap(); sleep(1)
        note("Л1 порядок", ladders.count == 0 && items(a).count > 3, "строк \(items(a).count)")
        a.buttons["card-reorder"].tap(); sleep(1)
        ladders.firstMatch.swipeLeft(); sleep(1)
        let del = a.buttons.matching(NSPredicate(format: "label IN {'Удалить', 'Delete'}")).firstMatch
        if del.exists { del.tap(); sleep(1) }
        note("Л1 удалена целиком", ladders.count == 2 && items(a).count == 0, "лесенок \(ladders.count), отдельных строк \(items(a).count)")
    }
}
