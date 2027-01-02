import XCTest

/// Аудит от лица пользователя. Проверка не падает на первой поломке: каждая строка — «AUDIT|номер|итог|что увидели».
@MainActor
final class Audit: XCTestCase {
    /// Каждая проверка — с чистого запуска, чтобы не начинать на экране, где остановилась прошлая.
    override func setUp() async throws { continueAfterFailure = false; let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.terminate(); a.launch() }
    override func tearDown() async throws { if let r = testRun, !r.hasSucceeded { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); dump(a, "fail_" + name.filter { $0.isLetter || $0.isNumber }) } }
    let devil = "workout-mbw-devil-s-mix"
    func note(_ id: String, _ ok: Bool?, _ t: String) { print("AUDIT|\(id)|\(ok == nil ? "не проверено" : ok! ? "работает" : "сломано")|\(t)") }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.activate(); return a }
    func dump(_ a: XCUIApplication, _ n: String) { try? a.debugDescription.write(toFile: "/tmp/audit_\(n).txt", atomically: true, encoding: .utf8) }

    func enter() -> XCUIApplication {
        let a = app()
        let tab = a.buttons["tab-workouts"], e = a.textFields["login-email"], pause = a.buttons["pause"]
        for _ in 0..<30 where !tab.exists && !e.exists && !pause.exists { usleep(400_000) }
        if !e.exists { for _ in 0..<8 where !playing(a) { usleep(400_000) }; if playing(a) { quit(a) } }   // плеер лежит поверх вкладок, вкладки видны в дереве
        if e.exists {
            e.tap(); e.typeText(ProcessInfo.processInfo.environment["QA_EMAIL"] ?? "qa@local.test")   // второй симулятор ходит под своей учёткой
            let p = a.secureTextFields["login-password"]; p.tap(); sleep(1); p.typeText("qapass123")
            a.buttons["login-button"].tap(); _ = tab.waitForExistence(timeout: 15); sleep(2)
            let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard"); for l in ["Not Now", "Не сейчас", "Don’t Allow", "Запретить"] { if sb.buttons[l].exists { sb.buttons[l].tap(); sleep(1) }; if a.buttons[l].exists { a.buttons[l].tap(); sleep(1) } }
        }
        return a
    }
    /// Выйти из тренировки без записи из любого состояния: идёт, на паузе, показан итог.
    func quit(_ a: XCUIApplication) {
        let pause = a.buttons["pause"], d = a.buttons["discard"], done = a.buttons["done"]
        for _ in 0..<4 {
            if pause.exists { pause.tap(); _ = d.waitForExistence(timeout: 4) }
            if done.exists { reveal(a, done); done.tap(); sleep(1) }
            guard d.exists else { break }
            reveal(a, d); d.tap()
            let ok = a.sheets.buttons.matching(NSPredicate(format: "label IN {'Выйти без сохранения', 'Exit without saving'}")).firstMatch
            if ok.waitForExistence(timeout: 5) { sleep(1); ok.tap() } else { dump(a, "quit") }
            sleep(2)
        }
        _ = a.buttons["tab-workouts"].waitForExistence(timeout: 8)
    }
    func playing(_ a: XCUIApplication) -> Bool { a.buttons["pause"].exists || a.buttons["discard"].exists || a.buttons["done"].exists }
    func relaunch() -> XCUIApplication { let a = app(); a.terminate(); a.launch(); return enter() }
    func find(_ a: XCUIApplication, _ q: String) {
        if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap(); sleep(1) }
        let s = a.searchFields.firstMatch; _ = s.waitForExistence(timeout: 25); sleep(1)
        for _ in 0..<4 where !a.keyboards.firstMatch.exists { s.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 2) }
        s.typeText(q + "\n"); sleep(1)
    }
    /// Открыть карточку и вернуть её к оригиналу, чтобы проверка начиналась с чистого места.
    func card(_ a: XCUIApplication, reset: Bool = false) {
        let row = a.buttons[devil]; if !row.exists { find(a, "Дьявольский") }
        _ = row.waitForExistence(timeout: 10); row.tap()
        XCTAssertTrue(a.buttons["card-start"].waitForExistence(timeout: 10), "карточка не открылась")
        if reset, a.buttons["card-reset"].waitForExistence(timeout: 2) {
            reveal(a, a.buttons["card-reset"]); a.buttons["card-reset"].tap()
            let ok = a.buttons["card-reset-ok"].firstMatch; if ok.waitForExistence(timeout: 3) { ok.tap() }; sleep(2)   // возврат к оригиналу спрашивает подтверждение
        }
    }
    func items(_ a: XCUIApplication) -> XCUIElementQuery { a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'card-item-'")) }
    func picks(_ a: XCUIApplication) -> XCUIElementQuery { a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick-' AND identifier != 'pick-place'")) }
    /// Довести элемент до видимой середины экрана: короткими шагами, сначала вниз по списку, потом вверх.
    @discardableResult func reveal(_ a: XCUIApplication, _ e: XCUIElement) -> Bool {
        let h = a.windows.firstMatch.frame.height, top = h * 0.16, bottom = h * 0.80
        func drag(_ from: CGFloat, _ to: CGFloat) { a.coordinate(withNormalizedOffset: .init(dx: 0.97, dy: from)).press(forDuration: 0.03, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.97, dy: to))); usleep(500_000) }
        var last: CGFloat = -1
        for i in 0..<22 {
            if e.exists { let y = e.frame.midY
                if abs(y - last) < 2 && e.isHittable { return true }   // список упёрся в край
                last = y
                if y > top && y < bottom && e.isHittable { return true }
                if y >= bottom { drag(0.62, 0.42) } else { drag(0.42, 0.62) }
            } else { i < 14 ? drag(0.68, 0.34) : drag(0.34, 0.68) }
        }
        return e.exists && e.isHittable
    }
    func firstItem(_ a: XCUIApplication) -> XCUIElement { let f = items(a).firstMatch; reveal(a, f); return f }
    func bumpValue(_ a: XCUIApplication, times: Int = 1) {   // «по подходам» вместо повторов подхода правится общий объём
        let one = a.buttons["ee-value-plus"], v = one.waitForExistence(timeout: 5) ? one : a.buttons["ee-volume-plus"]; for _ in 0..<times { v.tap() } }
    /// Переключить тренировку на «По подходам».
    func bySets(_ a: XCUIApplication) { let s = a.buttons["По подходам"].firstMatch; _ = s.waitForExistence(timeout: 4); reveal(a, s); s.tap(); sleep(1) }

    func test001PauseBottom() {
        let a = enter(); card(a); begin(a); a.buttons["pause"].tap(); sleep(2); let d = a.buttons["discard"], w = a.windows.firstMatch.frame
        for i in 0..<6 { note("пауза-низ \(i)", nil, "кнопка \(d.frame) нажимается \(d.isHittable), окно \(w)"); a.swipeUp(); sleep(1) }
        dump(a, "pause")
    }
    func test00Quit() {
        let a = enter(); note("выход-остаток", !playing(a), "после входа плеера нет"); card(a); begin(a); note("выход-идёт", playing(a), "тренировка идёт"); quit(a); note("выход", !playing(a) && a.buttons["tab-workouts"].isHittable, "вышли без записи")
        a.terminate(); a.launch(); sleep(6); note("выход-после перезапуска", !playing(a), "старая тренировка не вернулась")
    }
    // А1, 2А: правка на карточке и «Закрыть»
    func test01CloseLosesEdit() {
        let a = enter(); card(a, reset: true)
        let before = firstItem(a).label
        firstItem(a).tap(); bumpValue(a, times: 3); a.buttons["ee-done"].tap(); sleep(1)
        let edited = firstItem(a).label
        note("А1-правка", edited != before, "число меняется на карточке: \(before) → \(edited)")
        a.buttons["card-close"].tap(); sleep(1); card(a)
        let after = firstItem(a).label
        note("А1-закрыть", after == edited, "после «Закрыть» и повторного открытия: \(after)")
        a.buttons["card-close"].tap()
    }
    func test02SwipeLosesEdit() {
        let a = enter(); card(a, reset: true)
        let before = firstItem(a).label
        firstItem(a).tap(); bumpValue(a, times: 3)
        let nav = a.navigationBars.element(boundBy: a.navigationBars.count - 1)
        nav.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.2)).press(forDuration: 0.1, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.98))); sleep(2)
        let closed = !a.textFields["ee-value"].exists
        note("А1-смахнуть", closed ? firstItem(a).label != before : nil, "окно закрылось=\(closed); было \(before), стало \(firstItem(a).label)")
        if !closed { a.buttons["ee-done"].tap() }
        a.buttons["card-close"].tap()
    }
    // Замена, добавление, удаление, порядок до старта
    func test03CardOps() {
        let a = enter(); card(a, reset: true)
        _ = firstItem(a); let n0 = items(a).count, name0 = firstItem(a).label
        firstItem(a).tap()
        let rep = a.buttons["ee-replace"]; _ = rep.waitForExistence(timeout: 5); reveal(a, rep); rep.tap()
        let pick = picks(a).firstMatch
        let ok = pick.waitForExistence(timeout: 8); dump(a, "picker")
        if ok { pick.tap(); sleep(2) }
        note("А1-заменить", ok ? firstItem(a).label != name0 : nil, "было \(name0), стало \(a.buttons["card-start"].exists ? firstItem(a).label : "окно выбора не закрылось")")
        let order = a.buttons["card-reorder"]; reveal(a, order); note("А1-порядок", order.exists, "кнопка «Порядок» в разделе"); if order.exists { order.tap(); sleep(1); order.tap(); sleep(1) }
        note("А1-число упражнений", n0 > 0, "строк видно: \(n0)")
    }
    // «Вернуть оригинал» и формат; что показывает список
    func test04FormatAndReset() {
        let a = enter(); card(a, reset: true)
        let row0 = "—"
        let p = a.buttons["По подходам"].firstMatch; reveal(a, p)
        guard p.exists else { note("Б1-выбор", false, "нет выбора вида"); return }
        bySets(a)
        let chosen = p.isSelected ? "По подходам" : "По кругам"
        note("Б1-выбор", p.isSelected, "выбрано: \(chosen)")
        let line = firstItem(a).label
        note("Б1-строка", line.contains("всего"), "строка упражнения: \(line)")
        firstItem(a).tap()
        note("Б1-объём числом", a.textFields.matching(NSPredicate(format: "identifier CONTAINS 'volume' OR identifier CONTAINS 'ee-value'")).firstMatch.waitForExistence(timeout: 3), "поле, куда вписать общий объём")
        if a.buttons["ee-done"].exists { bumpValue(a); a.buttons["ee-done"].tap(); sleep(1) }
        a.buttons["card-close"].tap(); sleep(1)
        let row = a.buttons[devil]; _ = row.waitForExistence(timeout: 5)
        note("Б1-список", !row.label.contains("круг"), "строка списка при моих «Подходах»: \(row.label) \(row0)")
        card(a)
        reveal(a, p)
        note("Б1-запомнился", p.isSelected, "после переоткрытия: \(p.label) \(p.value as? String ?? "")")
        p.tap(); let first = a.buttons["Круговая"].firstMatch; if first.waitForExistence(timeout: 2) { sleep(1); first.tap() } else { dump(a, "format_menu"); a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.05)).tap() }
        sleep(1); if a.buttons["card-close"].exists { a.buttons["card-close"].tap() }
    }
    // Выключенная разминка запоминается?
    func test05WarmupToggle() {
        let a = enter(); card(a)
        let t = a.switches["card-warmup-toggle"]; reveal(a, t)
        let v0 = t.value as? String ?? "?"; t.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(1)
        let v1 = t.value as? String ?? "?"
        a.buttons["card-close"].tap(); sleep(1); card(a); reveal(a, t)
        note("А1-разминка", v1 != v0 ? (t.value as? String ?? "?") == v1 : nil, "переключил \(v0)→\(v1), после переоткрытия \(t.value as? String ?? "?")")
        a.buttons["card-close"].tap()
    }

    func begin(_ a: XCUIApplication) {
        // без разминки, чтобы сразу попасть в основную часть
        let t = a.switches["card-warmup-toggle"]; reveal(a, t)
        if (t.value as? String) == "1" { t.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap() }
        a.buttons["card-start"].tap(); _ = a.staticTexts["step"].waitForExistence(timeout: 12); sleep(1)
        let st = a.staticTexts["status"], tl = a.staticTexts["target-left"]
        for _ in 0..<40 where !tl.exists && !(st.exists && st.label.contains("КРУГ")) { if a.buttons["next"].exists { a.buttons["next"].tap() }; usleep(600_000) }
    }
    /// Одним снимком: по номерам элементы читать нельзя, пока экран сменяется.
    func screenText(_ a: XCUIApplication) -> String {
        guard let root = try? a.snapshot() else { return "" }
        var out: [String] = []
        func walk(_ e: XCUIElementSnapshot) { if e.elementType == .staticText, !e.label.isEmpty { out.append(e.label) }; e.children.forEach(walk) }
        walk(root)
        return out.prefix(25).joined(separator: " · ")
    }

    // А2: «Изменить тренировку» на упражнении и на отдыхе
    func test06EditDuringWorkout() {
        let a = enter(); card(a, reset: true); begin(a)
        note("А2-старт", a.staticTexts["step"].exists, "статус \(a.staticTexts["status"].label), упражнение \(a.staticTexts["step"].label)")
        let e = a.buttons["edit-plan"]
        note("А2-кнопка на упражнении", e.exists && e.isHittable, "«Изменить» на экране упражнения")
        if e.exists { e.tap(); _ = a.buttons["pe-done"].waitForExistence(timeout: 5)
            note("А2-добавить на упражнении", a.buttons["pe-add-current"].exists, "«Добавить упражнение после этого»")
            let name = a.staticTexts["step"].label
            a.buttons["pe-replace-current"].tap(); let p = picks(a).firstMatch
            if p.waitForExistence(timeout: 8) { p.tap(); sleep(2) }
            note("А2-заменить", a.staticTexts["step"].label != name, "\(name) → \(a.staticTexts["step"].label)") }
        a.buttons["next"].tap(); sleep(2)
        dump(a, "rest"); let rest = screenText(a)
        note("В16-отдых", nil, "экран отдыха: \(rest)")
        let e2 = a.buttons["edit-plan"]
        note("А2-кнопка на отдыхе", e2.exists && e2.isHittable, "«Изменить» на отдыхе")
        if e2.exists { e2.tap() } else { a.buttons["pause"].tap(); let w = a.buttons["edit-workout"]; if w.waitForExistence(timeout: 4) { reveal(a, w); w.tap() } }
        if a.buttons["pe-done"].waitForExistence(timeout: 5) { dump(a, "editor_rest")
            note("А2-добавить на отдыхе", a.buttons["pe-add-rest"].exists || a.buttons["pe-add-current"].exists, "«Добавить упражнение» в окне правки на отдыхе")
            a.buttons["pe-done"].tap() } else { dump(a, "noeditor"); note("А2-добавить на отдыхе", nil, "окно правки не открылось") }
        sleep(1); quit(a)
    }
    // А5, А4: сделал больше — следующий круг и следующая тренировка
    func test07RememberDone() {
        let a = enter(); card(a, reset: true); let line = firstItem(a).label; begin(a)
        let reps0 = a.descendants(matching: .any)["reps"].firstMatch.label, st = a.staticTexts["step"].label
        for _ in 0..<4 { a.buttons["reps-plus"].tap() }
        let done = a.descendants(matching: .any)["reps"].firstMatch.label
        a.buttons["next"].tap(); sleep(1)
        var same = "не дошли"
        for _ in 0..<60 { if a.staticTexts["step"].exists, a.staticTexts["step"].label == st, a.staticTexts["status"].label.contains("2/") { same = a.descendants(matching: .any)["reps"].firstMatch.label; break }
            if a.buttons["next"].exists { a.buttons["next"].tap() }; usleep(500_000) }
        note("А5-следующий круг", same == "не дошли" ? nil : same == done, "план \(reps0), сделал \(done), во 2-м круге стоит \(same)")
        a.buttons["pause"].tap(); let f = a.buttons["finish"]; _ = f.waitForExistence(timeout: 5); reveal(a, f); f.tap(); sleep(1)
        for t in ["Завершить", "Закончить", "Завершить тренировку"] where a.sheets.buttons[t].exists || a.alerts.buttons[t].exists { (a.sheets.buttons[t].exists ? a.sheets.buttons[t] : a.alerts.buttons[t]).tap(); break }
        let d = a.buttons["done"]; let sum = d.waitForExistence(timeout: 10); dump(a, "summary")
        note("З-итог", sum, "после «Завершить» открылся итог: \(screenText(a).prefix(300))")
        sleep(4); if sum { reveal(a, d); d.tap() }
        sleep(2); card(a); let again = firstItem(a).label
        note("А4-запомнилась", again != line, "до тренировки: \(line); сделал \(done); карточка после: \(again)")
        a.buttons["card-close"].tap()
    }
    // Б1: порции в «подходах», остаток, правка на подходе и отдыхе, убитое приложение
    /// Переключателя «По кругам | По подходам» на карточке больше нет: формат тренировки задан и не меняется (ответ владельца).
    func test08Sets() throws {
        throw XCTSkip("переключателя «По подходам» на карточке нет (ответ владельца: формат не переключается)")
    }
    func test08SetsOld() {
        var a = enter(); card(a, reset: true)
        bySets(a)
        begin(a)
        let left = a.staticTexts["target-left"]
        guard left.waitForExistence(timeout: 5) else { dump(a, "sets"); note("Б1-порции", false, "нет строки «осталось»: \(screenText(a))"); quit(a); return }
        let l0 = left.label, step0 = a.staticTexts["step"].label
        note("А2-изменить на подходе", a.buttons["edit-plan"].exists, "кнопка «Изменить» на экране подхода")
        for _ in 0..<5 { a.buttons["reps-minus"].tap() }; a.buttons["next"].tap(); sleep(2)
        note("Б1-порции", left.label != l0, "\(l0) → \(left.label), сделано \(a.staticTexts["portions"].label)")
        note("А2-изменить на отдыхе в подходах", a.buttons["edit-plan"].exists, "кнопка «Изменить» на отдыхе")
        let l1 = left.label; a.terminate(); a = app(); a.launch(); sleep(5); dump(a, "after_kill")
        note("Б3-убили приложение", left.exists && left.label == l1, "было «\(l1)», после запуска: \(left.exists ? left.label : String(screenText(a).prefix(200)))")
        if a.buttons["continue-workout"].exists { a.buttons["continue-workout"].tap(); sleep(2) }
        note("Б3-упражнение", a.staticTexts["step"].exists ? a.staticTexts["step"].label == step0 : nil, "\(step0)")
        quit(a)
        card(a); pick(a, format: "Круговая")
        a.buttons["card-close"].tap()
    }
    // К1, 2Б: одни и те же запросы во всех местах с поиском
    let queries = ["ганнибал", "отжимания ганнибала", "отжимания ганнила", "ганибала", "отжимания гонибала", "французские отжимания", "hannibal", "французский жим"]
    func retype(_ a: XCUIApplication, _ f: XCUIElement, _ q: String) {
        f.tap(); let v = f.value as? String ?? ""; f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count + 1)); f.typeText(q); sleep(1)
    }
    func hits(_ r: XCUIElementQuery) -> String { let n = r.count; return "\(n) найдено" + (n > 0 ? ", первое «\(r.element(boundBy: 0).label)»" : "") }
    func good(_ q: String, _ s: String) -> Bool { q == "французский жим" ? s.contains("Французский жим") : s.contains("Разгибания на трицепс с весом тела") || s.contains("узким хватом") }
    func test09SearchPicker() {
        let a = enter(); card(a, reset: true); let add = a.buttons["card-add"]; reveal(a, add); add.tap(); sleep(3)
        let f = a.searchFields.allElementsBoundByIndex.count > 1 ? a.searchFields.element(boundBy: a.searchFields.count - 1) : a.searchFields.firstMatch   // под окном лежит поле списка
        _ = f.waitForExistence(timeout: 8); sleep(2)
        for q in queries { retype(a, f, q); let h = hits(picks(a)); note("К1-добавить упражнение: \(q)", good(q, h), h) }
    }
    func test10SearchExercises() {
        let a = relaunch(); a.buttons["tab-exercises"].tap(); let f = a.textFields["ex-search"]; _ = f.waitForExistence(timeout: 10); sleep(2)
        for q in queries { retype(a, f, q); let r = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fav-'")); dump(a, "ex"); let names = screenText(a)
            note("К1-упражнения: \(q)", good(q, names), "карточек \(r.count), счётчик \(a.staticTexts["ex-count"].label)") }
    }
    func test11SearchLog() {
        let a = relaunch(); a.buttons["workout-add"].tap(); let l = a.buttons["workout-log"]; _ = l.waitForExistence(timeout: 4); l.tap()
        let b = a.buttons["log-add-ex"]; if b.waitForExistence(timeout: 6) { b.tap(); sleep(3) }
        let n = a.searchFields.count, f = n > 1 ? a.searchFields.element(boundBy: n - 1) : a.searchFields.firstMatch; guard f.waitForExistence(timeout: 6) else { dump(a, "log"); note("К1-внести", nil, "поле поиска не найдено"); return }; sleep(2)
        for q in queries { retype(a, f, q); let h = hits(a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'log-ex-'"))); note("К1-внести: \(q)", good(q, h), h) }
    }
    func test12SearchWorkouts() {
        let a = relaunch(); let f = a.searchFields.firstMatch; _ = f.waitForExistence(timeout: 10)
        for q in ["пресс", "ноги", "выход силой", "ганнибал", "отжимания ганнибала"] { if a.buttons["workouts-reset"].exists { a.buttons["workouts-reset"].tap(); sleep(1) }
            retype(a, f, q); sleep(1); let c = a.staticTexts["workouts-count"].exists ? a.staticTexts["workouts-count"].label : "пусто"
            note("К2-\(q)", c != "пусто", "\(c); подсказок \(a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sug-'")).count)") }
    }
}

@MainActor
final class AuditSearchFocus: XCTestCase {
    /// Нажал на строку поиска — появилась клавиатура, текст вводится.
    func testFocus() {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.terminate(); a.launch()
        let s = a.searchFields.firstMatch
        if !s.waitForExistence(timeout: 12) { print("AUDIT|К6-поиск экран|не проверено|\(a.staticTexts.allElementsBoundByIndex.prefix(20).map(\.label)) кнопки \(a.buttons.allElementsBoundByIndex.prefix(20).map(\.identifier))"); return }
        sleep(2)
        print("AUDIT|К6-поиск рамка|не проверено|поле \(s.frame), нажимается \(s.isHittable), окно \(a.windows.firstMatch.frame)")
        for n in 1...3 { s.tap(); let k = a.keyboards.firstMatch.waitForExistence(timeout: 4)
            print("AUDIT|К6-поиск нажатие \(n)|\(k ? "работает" : "сломано")|клавиатура \(k), фокус \(s.value(forKey: "hasKeyboardFocus") ?? "?"), кнопок \(a.buttons.count)")
            if k { break } }
        try? a.debugDescription.write(toFile: "/tmp/audit_focus.txt", atomically: true, encoding: .utf8)
    }
}
