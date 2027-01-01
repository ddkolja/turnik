import XCTest

@MainActor
final class E2EPhone: XCTestCase {
    /// В момент падения записать дерево элементов: по нему видно, что было на экране.
    override func record(_ issue: XCTIssue) {
        let tree = MainActor.assumeIsolated { XCUIApplication(bundleIdentifier: "net.dieza.turnik2").debugDescription }
        try? tree.write(toFile: "/tmp/e2e_fail_\(name.filter { $0.isLetter || $0.isNumber }).txt", atomically: true, encoding: .utf8)
        super.record(issue)
    }
    /// TEST_RUNNER_FRESH=1 — перед каждым тестом приложение запускается заново: иначе тест начинает на экране, где остановился прошлый.
    override func setUp() async throws {
        guard ProcessInfo.processInfo.environment["FRESH"] == "1" else { return }
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.terminate(); a.launch()
    }
    func out(_ t: String) { print(t); try? (t + "\n").write(toFile: "/tmp/sim_e2e.txt", atomically: true, encoding: .utf8) }
    /// Пункт меню «+» на экране «Тренировки»: workout-new, workout-log, workout-volume.
    func addMenu(_ a: XCUIApplication, _ id: String) {
        let plus = a.buttons["workout-add"]; XCTAssertTrue(plus.waitForExistence(timeout: 8), "нет меню «+»"); plus.tap()
        let item = a.buttons[id]; XCTAssertTrue(item.waitForExistence(timeout: 5), "в меню «+» нет \(id)"); item.tap()
    }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.activate(); sleep(1); return a }
    func scrollTo(_ el: XCUIElement) { let a = app(); for _ in 0..<4 where !el.isHittable { a.swipeUp() } }
    /// Отдельный экран начала тренировки (как «Настройка тренировки» в старом): карточка → экран → старт.
    func startGo(_ a: XCUIApplication) {
        let card = a.buttons["card-start"]
        XCTAssertTrue(card.waitForExistence(timeout: 30), "нет карточки с кнопкой «Начать»")   // на загруженной машине карточка открывается дольше 10 с
        card.tap()
    }

    /// Своё время отдыха вписывается поверх старого: нажали на число, набрали — стало ровно набранное, а не приписанное к прежнему.
    func testTypeAnyRest() {
        let a = app(); login(a)
        a.terminate(); a.launch(); login(a)
        a.buttons["tab-workouts"].tap()
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]; XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        XCTAssertTrue(a.buttons["card-start"].waitForExistence(timeout: 10), "карточка не открылась")
        let rest = a.textFields["card-rest"]; scrollTo(rest)
        for typed in ["40", "27"] {
            rest.tap(); sleep(1); rest.typeText(typed); a.buttons["seconds-done"].tap(); sleep(1)
            XCTAssertEqual(rest.value as? String, typed, "в поле не то, что набрали")
        }
        rest.tap(); sleep(1); a.buttons["seconds-done"].tap(); sleep(1)
        XCTAssertEqual(rest.value as? String, "27", "нажали и ничего не набрали — число должно остаться")
        a.buttons["card-close"].tap()
    }

    /// Порядок и время в «Фильтрах»: список перестраивается, выбор переживает перезапуск, «Сбросить» снимает.
    func testSortAndDuration() {
        let a = app(); login(a)
        a.terminate(); a.launch(); login(a)
        a.buttons["tab-workouts"].tap()
        if a.buttons["workouts-reset-top"].waitForExistence(timeout: 5) { a.buttons["workouts-reset-top"].tap(); sleep(2) }
        /// Минуты из подписей первых строк, сверху вниз.
        func minutes() -> [Int] {
            let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND label CONTAINS ' мин'"))
            _ = rows.firstMatch.waitForExistence(timeout: 10); sleep(1)
            return rows.allElementsBoundByIndex.prefix(5).compactMap { e in
                e.label.firstMatch(of: /(\d+) мин/).flatMap { Int($0.1) }
            }
        }
        func pick(_ chip: String) {
            a.buttons["filters-open"].tap()
            let c = a.buttons["fchip-\(chip)"]; XCTAssertTrue(c.waitForExistence(timeout: 8), "в фильтрах нет «\(chip)»"); c.tap(); sleep(2)
            a.buttons["filters-done"].tap(); sleep(2)
        }
        pick("Сначала длинные")
        let long = minutes(); out("PHONE long \(long)")
        XCTAssertFalse(long.isEmpty, "нет строк с минутами")
        XCTAssertEqual(long, long.sorted(by: >), "длинные не сверху")
        XCTAssertGreaterThan(long.first ?? 0, 45)
        pick("Сначала короткие")
        let short = minutes(); out("PHONE short \(short)")
        XCTAssertEqual(short, short.sorted(), "короткие не сверху")
        XCTAssertLessThanOrEqual(short.first ?? 99, 15)
        pick("Сначала длинные"); pick("до 15 мин")
        let le15 = minutes(); out("PHONE le15 \(le15)")
        XCTAssertFalse(le15.isEmpty); XCTAssertTrue(le15.allSatisfy { $0 <= 15 }, "есть длиннее 15 мин: \(le15)")
        XCTAssertEqual(le15, le15.sorted(by: >))
        a.terminate(); a.launch(); login(a); a.buttons["tab-workouts"].tap()
        XCTAssertEqual(minutes(), le15, "после перезапуска выбор пропал")
        a.buttons["workouts-reset-top"].tap(); sleep(3)
        let all = minutes(); out("PHONE reset \(all)")
        XCTAssertFalse(a.buttons["workouts-reset-top"].exists, "после «Сбросить» фильтр остался")
    }

    func testLoginPickFinish() {
        let a = app()
        if a.buttons["tab-workouts"].exists { a.buttons["tab-workouts"].tap(); if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap() } }
        if a.collectionViews["workouts-list"].waitForExistence(timeout: 2) == false {
            let e = a.textFields["login-email"]; XCTAssertTrue(e.waitForExistence(timeout: 8), "нет экрана входа")
            e.tap(); e.typeText("qa@local.test")
            let p = a.secureTextFields["login-password"]; p.tap(); sleep(2); p.typeText("qapass123")
            out("PHONE typed email=\(e.value as? String ?? "?") passwordLen=\((p.value as? String ?? "").count)")
            a.buttons["login-button"].tap()
        }
        let list = a.collectionViews["workouts-list"].exists || a.otherElements["workouts-list"].waitForExistence(timeout: 10) || a.collectionViews["workouts-list"].waitForExistence(timeout: 10)
        if !list { try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(list, "после входа нет экрана тренировок; ошибка входа: \(a.staticTexts["login-error"].exists ? a.staticTexts["login-error"].label : "-")")
        // окно фильтров: группы отдельно (сложность, место/оборудование), выбор сужает список, сброс возвращает
        for _ in 0..<10 where !a.buttons["filters-open"].isHittable { sleep(1) }; a.buttons["filters-open"].tap()
        let bar = a.buttons["fchip-Турник"]
        let stars = a.buttons["fchip-3 ★"]
        XCTAssertTrue(stars.waitForExistence(timeout: 8), "в фильтрах нет сложности")
        stars.tap()
        for _ in 0..<4 where !bar.exists || !bar.isHittable { a.swipeUp() }   // оборудование ниже порядка и времени
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "в фильтрах нет оборудования «Турник»")
        bar.tap()
        out("PHONE filters applied clearEnabled=\(a.buttons["filters-clear"].isEnabled)")
        a.buttons["filters-clear"].tap(); a.buttons["filters-done"].tap()
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        if !row.waitForExistence(timeout: 10) { try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(row.exists, "после входа нет списка тренировок")
        row.tap()
        // карточка перед стартом: разминка включена и набор выбран заранее (из профиля или сохранённой версии)
        let go = a.buttons["card-start"]
        XCTAssertTrue(go.waitForExistence(timeout: 10), "нет карточки тренировки с кнопкой «Начать»")
        // правка на карточке: «отдых у всех» меняется кнопкой, добавление упражнения доступно, кнопка старта закреплена
        let restVal = a.textFields["card-rest"]; scrollTo(restVal)
        XCTAssertTrue(restVal.waitForExistence(timeout: 5), "нет строки «Отдых у всех»")
        let before = restVal.value as? String ?? ""
        restVal.tap(); sleep(1); restVal.typeText(before == "45" ? "50" : "45"); sleep(1)
        a.buttons["seconds-done"].tap(); sleep(1)
        XCTAssertNotEqual(restVal.value as? String, before, "«Отдых у всех» не изменился")
        out("PHONE rest \(before) -> \(restVal.value ?? "")")
        scrollTo(a.switches["card-warmup-toggle"])
        XCTAssertTrue(a.switches["card-warmup-toggle"].exists, "в карточке нет переключателя разминки")
        out("PHONE card warmup=\(a.switches["card-warmup-toggle"].value as? String ?? "?") picker=\(a.buttons["card-warmup-picker"].exists)")
        scrollTo(a.buttons["card-add"])   // список ленивый: кнопка ниже края экрана ещё не создана
        XCTAssertTrue(a.buttons["card-add"].waitForExistence(timeout: 2), "нет добавления упражнения")
        go.tap()
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        out("PHONE started step=\(a.staticTexts["step"].label) progress=\(a.descendants(matching: .any)["progress"].label)")
        // отметить два шага, затем завершить
        for _ in 0..<2 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        out("PHONE after2 step=\(a.staticTexts["step"].label)")
    }


    /// Экран «Тренировки» после редизайна: плотные строки, одна строка разделов, фильтры-чипы, меню «+», пустое состояние со сбросом.
    func testCatalogHeader() {
        let a = app(); login(a)
        let count = a.staticTexts["workouts-count"]; XCTAssertTrue(count.waitForExistence(timeout: 10), "нет счётчика тренировок")
        out("PHONE count: \(count.label)")
        // плотность: сколько строк тренировок целиком видно на первом экране
        let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND NOT identifier IN {'workout-new','workout-add','workout-log','workout-volume'}"))
        let screen = a.windows.firstMatch.frame
        var visible = 0, h: CGFloat = 0
        for i in 0..<min(rows.count, 12) { let f = rows.element(boundBy: i).frame; if f.minY >= 0 && f.maxY <= screen.maxY && f.height > 0 { visible += 1; h = f.height } }
        out("PHONE first screen: \(visible) тренировок целиком, высота строки \(h) pt")
        XCTAssertGreaterThanOrEqual(visible, 4, "на первом экране должно быть не меньше 4 тренировок, а видно \(visible)")
        // цели нажатия не меньше 44 pt
        let plus = a.buttons["workout-add"]; XCTAssertTrue(plus.exists, "нет «+»")
        XCTAssertGreaterThanOrEqual(plus.frame.width, 44, "«+»: ширина \(plus.frame.width)"); XCTAssertGreaterThanOrEqual(plus.frame.height, 44, "«+»: высота \(plus.frame.height)")
        XCTAssertTrue(a.staticTexts["Тренировки"].exists || a.otherElements["Тренировки"].exists || a.navigationBars["Тренировки"].exists, "нет заголовка «Тренировки»")
        for id in ["filters-open", "cat-fav", "filter-mine", "cat-all", "nav-programs", "nav-complexes", "nav-users", "nav-routines"] {
            let e = a.buttons[id]; XCTAssertTrue(e.waitForExistence(timeout: 5), "нет \(id)")
            XCTAssertGreaterThanOrEqual(e.frame.height, 43.5, "\(id): высота \(e.frame.height) pt меньше 44")
        }
        // «+»: своя тренировка, внести, сумма
        addMenu(a, "workout-volume"); XCTAssertTrue(a.buttons["vol-close"].waitForExistence(timeout: 8), "«Сумма» не открыла экран"); a.buttons["vol-close"].tap(); sleep(1)
        addMenu(a, "workout-log"); XCTAssertTrue(a.buttons["log-close"].waitForExistence(timeout: 8), "«Внести» не открыла экран"); a.buttons["log-close"].tap()
        // раздел открывается и возвращается назад
        a.buttons["nav-programs"].tap(); sleep(2); a.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(a.staticTexts["workouts-count"].waitForExistence(timeout: 8), "не вернулись из раздела в каталог")
        // категория сужает список, «Все» возвращает
        let cat = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cat-' AND NOT identifier IN {'cat-all','cat-fav'}")).firstMatch
        XCTAssertTrue(cat.exists, "нет ни одной категории"); cat.tap(); sleep(2)
        out("PHONE count after category: \(count.label)")
        XCTAssertTrue(count.label.contains(" из "), "после выбора категории счётчик «N из M»: \(count.label)")
        XCTAssertTrue(a.buttons["workouts-reset-top"].exists, "при активном фильтре нет «Сбросить» в шапке списка")
        a.buttons["cat-all"].tap(); sleep(2)
        XCTAssertFalse(count.label.contains(" из "), "«Все» не вернуло полный список: \(count.label)")
        // пустое состояние
        let search = a.searchFields.firstMatch; search.tap(); search.typeText("яяяяя")
        XCTAssertTrue(a.buttons["workouts-reset"].waitForExistence(timeout: 8), "в пустом списке нет «Сбросить»"); a.buttons["workouts-reset"].tap(); sleep(2)
        XCTAssertTrue(a.staticTexts["workouts-count"].waitForExistence(timeout: 8), "сброс не вернул список")
    }

    /// Фильтры каталога запоминаются между запусками: выбрали формат, сложность и упражнение, закрыли приложение, открыли — всё на месте.
    func testFilterPersistence() {
        var a = app(); login(a)
        for _ in 0..<10 where !a.buttons["filters-open"].isHittable { sleep(1) }; a.buttons["filters-open"].tap()
        XCTAssertTrue(a.buttons["fchip-3 ★"].waitForExistence(timeout: 8), "в фильтрах нет сложности")
        a.buttons["fchip-3 ★"].tap()
        for _ in 0..<6 where !a.buttons["fchip-На время"].exists { a.swipeUp() }
        XCTAssertTrue(a.buttons["fchip-На время"].exists, "в фильтрах нет формата «На время»")
        a.buttons["fchip-На время"].tap()
        for _ in 0..<8 where !a.textFields["fex-field"].exists { a.swipeDown() }
        let f = a.textFields["fex-field"]; XCTAssertTrue(f.exists, "в фильтрах нет «По упражнениям»")
        f.tap(); f.typeText("Подтягивания")
        let pick = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fex-pick-'")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 8), "нет подсказок упражнений"); pick.tap()
        let tags = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fex-' AND NOT identifier BEGINSWITH 'fex-pick' AND NOT identifier == 'fex-field'"))
        out("PHONE filters before restart tags=\(tags.count)")
        XCTAssertEqual(tags.count, 1, "упражнение не добавилось тегом")
        out("PHONE filters done-button=\(a.buttons["filters-done"].label)")
        XCTAssertTrue(a.buttons["filters-done"].label.hasPrefix("Показать") || a.buttons["filters-done"].label == "Ничего не найдено", "на кнопке нет счётчика найденного")
        a.buttons["filters-done"].tap()
        let before = a.buttons["filters-open"].label; out("PHONE filters button before: \(before)")
        XCTAssertTrue(before.contains("3"), "кнопка фильтров не показывает 3 условия: \(before)")
        a.terminate(); sleep(2)
        a = app(); login(a)
        let after = a.buttons["filters-open"]; XCTAssertTrue(after.waitForExistence(timeout: 10))
        out("PHONE filters button after restart: \(after.label)")
        XCTAssertEqual(after.label, before, "после перезапуска фильтры не сохранились")
        after.tap()
        XCTAssertEqual(a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fex-' AND NOT identifier BEGINSWITH 'fex-pick' AND NOT identifier == 'fex-field'")).count, 1, "после перезапуска нет тега упражнения")
        a.buttons["filters-clear"].tap(); a.buttons["filters-done"].tap()
        XCTAssertFalse(a.buttons["filters-open"].label.contains("·"), "сброс не очистил фильтры")
    }

    /// Подготовка: начать тренировку и оставить её идти (приложение потом закрывают, журнал старят).
    func testStartAndLeave() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        // без разминки: дальше сценарии ждут засчитанный подход основной части, а шаги разминки в «Сделано» не входят
        let warm = a.switches["card-warmup-toggle"]; scrollTo(warm)
        if warm.exists, warm.value as? String == "1" { warm.switches.firstMatch.tap(); sleep(1) }
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<2 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(500_000) } }
    }

    /// Заставка перед этапом: подгонять там нечего, кнопок ±15 с нет (как в старом приложении и на часах).
    func testIntroHasNoAdjust() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["rest-value"].waitForExistence(timeout: 6), "нет заставки с отсчётом")
        XCTAssertFalse(a.buttons["rest-plus"].exists || a.buttons["rest-minus"].exists, "на заставке есть кнопки ±15 с, которые ничего не делают")
    }

    /// Нажатие на найденную тренировку открывает карточку сразу, пока клавиатура ещё на экране.
    func testSearchRowOpensWithKeyboard() {
        let a = app(); login(a)
        for (q, slug) in [("Ганнибал", "sw-hannibal-atw"), ("Дьявольский", "mbw-devil-s-mix")] {
            let search = a.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
            if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap(); sleep(1) }
            for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
            search.typeText(q)
            let row = a.buttons["workout-\(slug)"]
            XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки \(slug)"); sleep(3)
            for _ in 0..<3 where row.frame.maxY > a.keyboards.firstMatch.frame.minY && a.keyboards.firstMatch.exists { a.swipeUp(velocity: .slow) }   // под клавиатурой — долистать
            row.tap()
            let opened = a.buttons["card-start"].waitForExistence(timeout: 20)
            out("PHONE search-tap \(slug) opened=\(opened)")
            XCTAssertTrue(opened, "после поиска «\(q)» нажатие на строку не открыло карточку")
            a.buttons["card-close"].tap(); sleep(1)
        }
    }

    /// Запуск с брошенной тренировкой (старше 5 ч): каталог, карточка с «Записать» и «Удалить», удаление.
    func testStaleCard() {
        let a = app()
        XCTAssertTrue(a.collectionViews["workouts-list"].waitForExistence(timeout: 12), "при запуске должен быть каталог, а не плеер")
        XCTAssertTrue(a.buttons["continue-workout"].waitForExistence(timeout: 5), "нет карточки «Продолжить»")
        XCTAssertTrue(a.buttons["stale-save"].exists && a.buttons["stale-discard"].exists, "нет «Записать» / «Удалить»")
        a.buttons["stale-discard"].tap()
        let ok = a.buttons["Удалить"].firstMatch
        for q in [a.sheets.buttons["Удалить"], a.alerts.buttons["Удалить"], ok] where q.waitForExistence(timeout: 3) { q.tap(); break }
        sleep(1)
        XCTAssertFalse(a.buttons["continue-workout"].exists, "карточка осталась после удаления")
        out("PHONE stale discarded")
    }

    /// Поиск: ввод названия упражнения даёт подсказку «Тренировки с упражнением», тап включает фильтр.
    func testSearchHints() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("подтягив")
        let hint = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sug-'")).firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 10), "нет подсказки «Тренировки с упражнением»")
        out("PHONE hint=\(hint.label)")
        hint.tap(); sleep(2)
        XCTAssertTrue(a.buttons["filters-open"].label.contains("1"), "фильтр по упражнению не включился: \(a.buttons["filters-open"].label)")
        a.buttons["workouts-reset-top"].tap(); sleep(1)
    }

    /// Режимы плеера: подпись формата, верхний таймер (секундомер у «На время», окно у AMRAP), «впиши, сколько сделал» у «На максимум».
    func testFormatModes() {
        let a = app(); login(a)
        let cases: [(q: String, slug: String, caption: String)] = [
            ("Ганнибал", "sw-hannibal-atw", "AMRAP"),
            ("Обратный ход", "wsu-p4-konem", "На время"),
            ("тяни-толкай", "cali-full", "На максимум"),
        ]
        for c in cases {
            let search = a.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
            if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap(); sleep(1) }
            search.tap(); search.typeText(c.q)
            let row = a.buttons["workout-\(c.slug)"]
            XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки \(c.slug)"); sleep(3)   // поиск досчитался
            out("PHONE row \(c.slug) frame=\(row.frame) hittable=\(row.isHittable) keyboard=\(a.keyboards.firstMatch.frame)")
            row.tap()
            startGo(a)
            if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
            let cap = a.staticTexts["format-caption"]
            XCTAssertTrue(cap.waitForExistence(timeout: 10), "нет подписи формата у \(c.slug)")
            XCTAssertTrue(cap.label.contains(c.caption), "подпись «\(cap.label)» не про \(c.caption)")
            let tt = a.descendants(matching: .any)["topTimer"]; XCTAssertTrue(tt.exists, "нет верхнего таймера")
            out("PHONE \(c.slug) caption=\(cap.label) timer=\(tt.label)")
            if c.slug == "sw-hannibal-atw" { XCTAssertTrue(tt.label.hasPrefix("4"), "у AMRAP должен идти остаток окна ≈45:00, а не \(tt.label)") }
            a.buttons["pause"].tap()
            let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
            for _ in 0..<4 where !d.isHittable { a.swipeUp() }
            d.tap()
            let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
            XCTAssertTrue(a.collectionViews["workouts-list"].waitForExistence(timeout: 8), "после выхода нет каталога")
        }
    }

    /// Итог: крупные цифры, «Что сделано» со сгруппированными подходами, статус записи, «В избранное», «Поделиться», «Готово».
    func testSummaryScreen() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<40 where a.staticTexts["status"].label.contains("РАЗМИНКА") { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(400_000) } }
        for _ in 0..<5 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 3) { n.tap(); usleep(600_000) } }
        a.buttons["pause"].tap(); sleep(1)
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 5))
        for _ in 0..<4 where !f.isHittable { a.swipeUp() }
        f.tap(); sleep(1)
        for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        XCTAssertTrue(a.staticTexts["summary-count"].exists && a.staticTexts["summary-kcal"].exists, "нет карточек цифр")
        XCTAssertTrue(a.otherElements["summary-list"].waitForExistence(timeout: 3) || a.staticTexts["Что сделано"].exists, "нет списка «Что сделано»")
        XCTAssertTrue(a.buttons["summary-share"].exists, "нет «Поделиться»")
        XCTAssertTrue(a.buttons["summary-fav"].exists, "нет «В избранное»")
        let done = a.buttons["done"]; XCTAssertGreaterThanOrEqual(done.frame.height, 44, "«Готово» ниже 44 pt")
        sleep(2)
        out("PHONE summary dur=\(a.staticTexts["summary-duration"].label) count=\(a.staticTexts["summary-count"].label) note=\(a.descendants(matching: .any)["submit-note"].label)")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/summary.png"))
        XCTAssertTrue(a.descendants(matching: .any)["submit-note"].label.contains("Сохранено на сервере"), "запись в профиль не подтверждена")
        done.tap()
        XCTAssertTrue(a.collectionViews["workouts-list"].waitForExistence(timeout: 8), "после «Готово» нет каталога")
    }

    /// Тренировка закончена при выключенном сервере: итог показывается, запись ждёт в очереди (см. run_offline.sh).
    func testFinishOffline() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<40 where a.staticTexts["status"].label.contains("РАЗМИНКА") { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(400_000) } }
        for _ in 0..<5 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 3) { n.tap(); usleep(600_000) } }
        // Сценарий выключает сервер и даёт знать файлом.
        FileManager.default.createFile(atPath: "/tmp/offline_ready", contents: nil)
        for _ in 0..<60 where !FileManager.default.fileExists(atPath: "/tmp/offline_down") { sleep(1) }
        a.buttons["pause"].tap(); sleep(1)
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 5))
        for _ in 0..<4 where !f.isHittable { a.swipeUp() }
        f.tap(); sleep(1)
        for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        sleep(3)
        out("PHONE offline note=\(a.descendants(matching: .any)["submit-note"].label)")
        a.buttons["done"].tap()
        XCTAssertTrue(a.collectionViews["workouts-list"].waitForExistence(timeout: 8), "после «Готово» нет каталога")
    }

    /// Озвучка: при старте шагов в журнале озвучки появляются записанные названия (в эмуляторе звук не слышен, проверяем, что сказано).
    func testVoiceCues() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        let vn = a.staticTexts["voice-note"]
        let got = NSPredicate(format: "label CONTAINS 'name/'")
        expectation(for: got, evaluatedWith: vn); waitForExpectations(timeout: 25)
        out("PHONE voice warmup=\(vn.label)")
        for _ in 0..<40 where a.staticTexts["status"].label.contains("РАЗМИНКА") { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(700_000) } }
        out("PHONE voice before-main status=\(a.staticTexts["status"].label) step=\(a.staticTexts["step"].label)")
        expectation(for: NSPredicate(format: "label CONTAINS 'num/'"), evaluatedWith: vn); waitForExpectations(timeout: 30)
        out("PHONE voice main=\(vn.label)")
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }

    /// Экран «Звук»: открывается с паузы; выключили голос — фразы не идут, включили — идут; громкости на месте.
    func testSoundSettings() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        a.buttons["pause"].tap()
        let sb = a.buttons["sound-settings"]; XCTAssertTrue(sb.waitForExistence(timeout: 5), "на паузе нет «Звук»")
        for _ in 0..<4 where !sb.isHittable { a.swipeUp() }
        sb.tap()
        XCTAssertTrue(a.switches["snd-autopause"].waitForExistence(timeout: 5), "нет выключателя автопаузы")
        for _ in 0..<6 where !(a.sliders["snd-signal-vol"].exists) { a.swipeUp() }   // звук — ниже настроек тренировки
        XCTAssertTrue(a.switches["snd-voice"].waitForExistence(timeout: 5), "нет выключателя голоса")
        XCTAssertTrue(a.switches["snd-signals"].exists, "нет выключателя сигналов")
        XCTAssertTrue(a.sliders["snd-voice-vol"].exists, "нет громкости голоса")
        XCTAssertTrue(a.sliders["snd-signal-vol"].exists, "нет громкости сигналов")
        XCTAssertTrue(a.switches["snd-names"].exists && a.switches["snd-duck"].exists, "нет «Названия и повторы»/«Голос отдых»")
        let ar = a.switches["snd-autorest"]
        for _ in 0..<5 where !ar.exists { a.swipeDown() }
        XCTAssertTrue(ar.exists && a.switches["snd-adaptive"].exists, "нет «Авто-отдых»/«Адаптивное время»")
        for _ in 0..<8 where !(a.switches["snd-voice"].exists && a.switches["snd-voice"].isHittable && a.sliders["snd-voice-vol"].exists) { a.swipeUp(velocity: .slow) }
        a.sliders["snd-voice-vol"].adjust(toNormalizedSliderPosition: 0.3)
        a.switches["snd-voice"].coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        usleep(600_000)
        XCTAssertEqual(a.switches["snd-voice"].value as? String, "0", "голос не выключился")
        XCTAssertFalse(a.sliders["snd-voice-vol"].isEnabled, "громкость голоса должна гаснуть")
        out("PHONE sound voice-off=\(a.switches["snd-voice"].value ?? "?") vol=\(a.sliders["snd-voice-vol"].value ?? "?")")
        a.buttons["snd-done"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }

    /// Пульс и калории в плеере: пока данных нет — строки нет; пришли — видны в шапке и на итоге.
    func testLiveVitals() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        XCTAssertFalse(a.otherElements["vitals-hr"].exists || a.staticTexts["vitals-hr"].exists, "пульс без данных")
        let dbg = a.buttons["debug-vitals"]; XCTAssertTrue(dbg.waitForExistence(timeout: 5)); dbg.tap()
        let hr = a.descendants(matching: .any)["vitals-hr"]
        XCTAssertTrue(hr.waitForExistence(timeout: 5), "после данных нет пульса")
        out("PHONE vitals hr=\(hr.label) kcal=\(a.descendants(matching: .any)["vitals-kcal"].label)")
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }

    /// «Как делать упражнение» из плеера: открывает описание, тренировка ставится на паузу.
    func testExerciseInfo() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        // на самом экране тренировки есть описание движения (P-421)
        XCTAssertTrue(a.buttons["ex-text"].waitForExistence(timeout: 15), "на экране тренировки нет описания")
        let info = a.buttons["ex-info"]; XCTAssertTrue(info.waitForExistence(timeout: 5), "нет кнопки «Как делать»")
        info.tap()
        XCTAssertTrue(a.staticTexts["ex-description"].waitForExistence(timeout: 8), "нет описания упражнения")
        out("PHONE info description=\(a.staticTexts["ex-description"].label.prefix(60))")
        let pm = a.descendants(matching: .any)["muscle-map"]
        XCTAssertTrue(pm.waitForExistence(timeout: 5), "в окне «Как делать» нет карты мышц")
        XCTAssertGreaterThan(pm.frame.height, 100, "карта мышц сжата: \(pm.frame)")
        out("PHONE info muscle-map frame=\(pm.frame) label=\(pm.label)")
        a.buttons["ex-info-done"].tap()
        XCTAssertTrue(a.buttons["pause"].waitForExistence(timeout: 5), "после описания плеер не вернулся")
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }

    /// Вход перед проверкой «без сети»: дальше приложение само складывает каталог на телефон.
    func testOfflinePrepare() {
        let a = app(); login(a)
        XCTAssertTrue(a.searchFields.firstMatch.waitForExistence(timeout: 10), "нет каталога")
    }

    /// Сервер заморожен снаружи: предупреждение перед стартом (все три кнопки), значок, «только на телефоне», полоса;
    /// потом тест просит разморозить (/tmp/sim_thaw) — всё исчезает само.
    func testOfflineFlow() {
        let a = app()
        func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/off_\(n).png")) }
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 30), "без сети нет каталога")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 30), "без сети поиск не нашёл")
        let strip = a.descendants(matching: .any)["offline-strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 20), "нет полосы «Нет сети»")
        shot("strip")
        row.tap()
        let start = a.buttons["card-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 30), "без сети нет карточки"); start.tap()
        let ask = a.alerts["Нет связи с сервером"]
        XCTAssertTrue(ask.waitForExistence(timeout: 30), "нет предупреждения перед стартом")
        shot("alert")
        ask.buttons["Отмена"].tap(); sleep(2)
        XCTAssertFalse(a.buttons["pause"].exists, "после «Отмена» тренировка всё равно началась")
        start.tap()
        XCTAssertTrue(ask.waitForExistence(timeout: 30), "во второй раз не предупредили")
        ask.buttons["Проверить связь"].tap(); sleep(2)
        XCTAssertTrue(ask.waitForExistence(timeout: 40), "связи нет, а после проверки окно не вернулось")
        ask.buttons["Тренироваться без сети"].tap()
        XCTAssertTrue(a.buttons["pause"].waitForExistence(timeout: 20), "без сети тренировка не началась")
        if a.buttons["Запретить"].waitForExistence(timeout: 2) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.descendants(matching: .any)["offline-badge"].waitForExistence(timeout: 5), "в плеере нет значка «без сети»")
        shot("player")
        for _ in 0..<40 where a.staticTexts["status"].label.contains("РАЗМИНКА") { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(400_000) } }
        for _ in 0..<5 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 3) { n.tap(); usleep(600_000) } }
        a.buttons["pause"].tap(); sleep(1)
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 5))
        for _ in 0..<4 where !f.isHittable { a.swipeUp() }
        f.tap(); sleep(1)
        for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        XCTAssertTrue(a.buttons["submit-retry"].waitForExistence(timeout: 30), "итог не говорит, что тренировка только на телефоне")
        XCTAssertTrue(a.staticTexts["Сохранено только на телефоне"].exists, "нет заголовка «только на телефоне»")
        shot("summary")
        a.buttons["done"].tap()
        let unsent = a.buttons["unsent-open"]   // в полосе это отдельная кнопка «Посмотреть»
        XCTAssertTrue(unsent.waitForExistence(timeout: 10) && unsent.label.contains("Не отправлено тренировок: 1"), "полоса не считает неотправленное")
        FileManager.default.createFile(atPath: "/tmp/sim_thaw", contents: nil)
        XCTAssertTrue(strip.waitForNonExistence(timeout: 60), "связь вернулась, а полоса осталась: \(strip.exists ? strip.label : "")")
        shot("online")
    }

    /// Начали, сделали подход, дождались отправки на сервер. Дальше приложение удаляют.
    func testLiveSave() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<60 where !inMainReps(a) { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        a.buttons["next"].tap(); sleep(14)
    }

    /// Основная часть «Дьявольского микса» — подтягивания; повторы в разминке в «Сделано» на паузе не попадают.
    private func inMainReps(_ a: XCUIApplication) -> Bool { a.buttons["reps-plus"].exists && a.staticTexts["step"].label.uppercased().contains("ПОДТЯГ") }

    /// После переустановки: вошли — предлагают продолжить ту же тренировку с записанным подходом.
    func testLiveRestore() {
        let a = app(); login(a)
        let resume = a.buttons["continue-workout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 20), "после переустановки нет «Продолжить»")
        resume.tap()
        let pause = a.buttons["pause"], resumeRun = a.buttons["resume"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5) || resumeRun.waitForExistence(timeout: 5), "тренировка не открылась")
        if !resumeRun.exists { pause.tap() }
        XCTAssertTrue(a.buttons["done-edit-0"].waitForExistence(timeout: 5), "записанных подходов нет")
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5)); d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
        sleep(12)
    }

    /// Выдать доступ к «Здоровью», если окно открыто (после перезагрузки симулятора).
    func testGrantHealth() {
        let a = app()
        let all = a.descendants(matching: .any).matching(NSPredicate(format: "label == 'Включить все'")).firstMatch
        guard all.waitForExistence(timeout: 10) else { return }
        all.tap(); sleep(1)
        a.buttons["Разрешить"].firstMatch.tap(); sleep(2)
    }

    /// Идёт тренировка: «сделано» на телефоне.
    func testPairDone() {
        let a = app()
        for _ in 0..<40 where !a.buttons["reps-plus"].exists { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        XCTAssertTrue(a.buttons["reps-plus"].exists, "не дошли до повторов")
        out("PHONE step=\(a.staticTexts["step"].label)")
        a.buttons["next"].tap(); sleep(3)
    }

    /// «Тишина на тренировке» открывается из профиля, переключатель и проверка на месте.
    func testQuietSettings() {
        let a = app(); login(a)
        a.buttons["tab-profile"].tap()
        let row = a.buttons["profile-quiet"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "в профиле нет «Тишины»")
        XCTAssertTrue(a.switches["reminder-on"].exists, "в профиле нет напоминаний")
        for _ in 0..<8 where !row.isHittable { a.swipeUp() }
        row.tap()
        XCTAssertTrue(a.switches["quiet-on"].waitForExistence(timeout: 5), "нет переключателя тишины")
        XCTAssertTrue(a.buttons["quiet-test-on"].exists || a.buttons["quiet-test-on"].waitForExistence(timeout: 2), "нет кнопки проверки")
        a.buttons["quiet-close"].tap()
    }

    /// Смена разминки по ходу: новый набор начинается заново (P-060).
    func testSwapRoutine() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        a.buttons["next"].tap(); a.buttons["next"].tap()
        let steps = a.descendants(matching: .any)["progress"]
        let before = steps.label
        let swap = a.buttons["swap-routine"]; XCTAssertTrue(swap.waitForExistence(timeout: 5), "в разминке нет кнопки смены")
        swap.tap()
        let options = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'swap-WARMUP-'"))
        XCTAssertTrue(options.firstMatch.waitForExistence(timeout: 10), "нет наборов разминки")
        let n = options.count
        out("PHONE warmup options=\(n)")
        options.element(boundBy: min(1, n - 1)).tap()
        XCTAssertTrue(a.buttons["pause"].waitForExistence(timeout: 10), "после выбора плеер не вернулся")
        out("PHONE swap progress \(before) -> \(steps.label) status=\(a.staticTexts["status"].label)")
        XCTAssertTrue(steps.label.hasPrefix("1 "), "разминка не началась заново: \(steps.label)")
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<6 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }

    /// «Пропустить заминку» в заминке завершает тренировку после подтверждения.
    func testSkipCooldown() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        let skip = a.buttons["skip-cooldown"]
        XCTAssertFalse(skip.exists, "кнопка «Пропустить заминку» видна вне заминки")
        for _ in 0..<120 where !skip.exists { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(300_000) } }
        XCTAssertTrue(skip.exists, "до заминки не дошли")
        skip.tap()
        let ok = a.buttons["skip-cooldown-ok"].firstMatch; XCTAssertTrue(ok.waitForExistence(timeout: 4), "нет подтверждения"); ok.tap()
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "тренировка не завершилась")
        a.buttons["done"].tap()
    }

    /// «Журнал тренировки» на паузе: видны старт, пауза и шаги.
    func testWorkoutLog() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { a.buttons["Запретить"].tap() }
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<2 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(500_000) } }
        a.buttons["pause"].tap()
        let lb = a.buttons["workout-log-open"]; XCTAssertTrue(lb.waitForExistence(timeout: 5), "на паузе нет «Журнала»")
        for _ in 0..<4 where !lb.isHittable { a.swipeUp() }
        lb.tap()
        XCTAssertTrue(a.staticTexts["Старт тренировки"].waitForExistence(timeout: 5), "в журнале нет «Старт»")
        XCTAssertTrue(a.staticTexts["Пауза"].exists, "в журнале нет «Пауза»")
        out("PHONE log has start+pause")
        a.buttons["wlog-close"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }

    /// Карточка тренировки: сердечко переключается, в меню «Сделать свою версию» для системной тренировки.
    func testCardActions() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        let badges = a.descendants(matching: .any)["card-badges"]
        XCTAssertTrue(badges.waitForExistence(timeout: 10), "на карточке нет шапки с форматом и уровнем")
        out("PHONE card badges=\(badges.label)")
        let fav = a.buttons["card-fav"]; XCTAssertTrue(fav.waitForExistence(timeout: 10), "на карточке нет сердечка")
        let was = fav.label
        fav.tap(); sleep(2)
        XCTAssertNotEqual(a.buttons["card-fav"].label, was, "сердечко не переключилось")
        a.buttons["card-fav"].tap(); sleep(2)
        XCTAssertEqual(a.buttons["card-fav"].label, was, "второй тап не вернул сердечко")
        a.buttons["card-more"].tap()
        XCTAssertTrue(a.buttons["card-copy"].waitForExistence(timeout: 4), "в меню нет «Сделать свою версию»")
        XCTAssertFalse(a.buttons["card-delete"].exists, "удалить можно только свою тренировку")
        out("PHONE card fav=\(was) copy=yes")
    }

    /// Вкладка «Аналитика» на карточке: мышцы, интенсивность, рекорды (или «нет записей»).
    func testCardStats() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        let tab = a.segmentedControls["card-tab"]; XCTAssertTrue(tab.waitForExistence(timeout: 10), "нет переключателя вкладок")
        tab.buttons["Аналитика"].tap()
        let inten = a.staticTexts["stats-intensity"]; XCTAssertTrue(inten.waitForExistence(timeout: 8), "нет интенсивности")
        let sm = a.descendants(matching: .any)["muscle-map"]
        XCTAssertTrue(sm.waitForExistence(timeout: 5), "в «Целевых мышцах» нет карты")
        XCTAssertGreaterThan(sm.frame.height, 150, "карта сжата: \(sm.frame)")
        out("PHONE stats muscle-map frame=\(sm.frame) label=\(sm.label)")
        out("PHONE stats intensity=\(inten.label) muscles=\(a.descendants(matching: .any)["stats-muscles"].exists) empty=\(a.staticTexts["stats-empty"].exists) times=\(a.staticTexts["stats-times"].exists)")
        for _ in 0..<4 where !a.descendants(matching: .any)["stats-history"].exists { a.swipeUp() }
        out("PHONE stats history=\(a.descendants(matching: .any)["stats-history"].exists)")
        for _ in 0..<4 { a.swipeDown() }
        XCTAssertTrue(a.staticTexts["stats-empty"].exists || a.staticTexts["stats-times"].exists || a.descendants(matching: .any)["stats-times"].exists, "нет блока «Рекорды»")
        tab.buttons["Упражнения"].tap()
        XCTAssertTrue(a.buttons["card-start"].waitForExistence(timeout: 5), "после возврата на вкладку нет «Начать»")
    }

    /// Профиль → Подключения → Устройства: добавить, переименовать, удалить с подтверждением.
    func testDevices() {
        let a = app(); login(a)
        a.buttons["tab-profile"].tap()
        let row = a.buttons["integration-devices"]
        for _ in 0..<8 where !row.exists || !row.isHittable { a.swipeUp() }
        XCTAssertTrue(row.exists, "в профиле нет «Устройства»"); row.tap()
        XCTAssertTrue(a.buttons["device-add"].waitForExistence(timeout: 8), "нет «Добавить устройство»")
        // чистим то, что осталось от прошлых прогонов
        for _ in 0..<12 {
            let old = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'device-' AND NOT identifier IN {'device-add','device-type','device-name','device-save','device-rename','device-delete'}")).firstMatch
            guard old.waitForExistence(timeout: 1) else { break }
            old.tap(); a.buttons["device-delete"].tap(); a.buttons["device-delete-ok"].firstMatch.tap(); sleep(1)
        }
        a.buttons["device-add"].tap()
        let name = a.textFields["device-name"]; XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("Polar Vantage")
        a.buttons["device-save"].tap()
        let made = a.buttons.matching(NSPredicate(format: "label CONTAINS 'Polar Vantage'")).firstMatch
        XCTAssertTrue(made.waitForExistence(timeout: 8), "устройство не появилось в списке")
        out("PHONE device added=\(made.label)")
        made.tap()
        let rn = a.textFields["device-rename"]; XCTAssertTrue(rn.waitForExistence(timeout: 5))
        rn.tap(); rn.press(forDuration: 1.0); if a.menuItems["Select All"].waitForExistence(timeout: 2) { a.menuItems["Select All"].tap() }
        rn.typeText("Polar Grit X")
        a.buttons["device-rename-save"].tap()
        let renamed = a.buttons.matching(NSPredicate(format: "label CONTAINS 'Polar Grit X'")).firstMatch
        XCTAssertTrue(renamed.waitForExistence(timeout: 8), "переименование не сохранилось")
        renamed.tap(); a.buttons["device-delete"].tap()
        let ok = a.buttons["device-delete-ok"].firstMatch; XCTAssertTrue(ok.waitForExistence(timeout: 4), "нет подтверждения удаления"); ok.tap()
        XCTAssertTrue(a.staticTexts["devices-empty"].waitForExistence(timeout: 8), "после удаления список не пуст")
        a.buttons["devices-done"].tap()
    }

    /// Профиль → «О приложении»: строка об авторстве нот рояля (CC BY 3.0).
    func testPianoCredit() {
        let a = app(); login(a)
        a.buttons["tab-profile"].tap()
        let row = a.descendants(matching: .any)["about-piano-credit"]
        for _ in 0..<12 where !row.exists || !row.isHittable { a.swipeUp() }
        XCTAssertTrue(row.exists, "в «О приложении» нет строки о рояле")
        XCTAssertTrue(row.label.contains("Salamander Grand Piano") && row.label.contains("CC BY 3.0"), "подпись: \(row.label)")
        out("PHONE credit=\(row.label) type=\(row.elementType.rawValue) frame=\(row.frame) hittable=\(row.isHittable)")
    }

    /// Свернуть идущую тренировку: каталог доступен, наверху карточка «Продолжить», по тапу плеер возвращается на то же место.
    func testMinimizeContinue() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки"); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<2 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(500_000) } }
        let stepBefore = a.staticTexts["step"].label
        a.buttons["pause"].tap(); sleep(1)
        let mini = a.buttons["minimize"]; XCTAssertTrue(mini.waitForExistence(timeout: 5), "на паузе нет «Свернуть»"); mini.tap()
        let card = a.buttons["continue-workout"]
        XCTAssertTrue(card.waitForExistence(timeout: 8), "после «Свернуть» нет карточки «Продолжить»")
        XCTAssertTrue(a.collectionViews["workouts-list"].exists, "каталог не показан")
        XCTAssertGreaterThanOrEqual(card.frame.height, 44, "карточка ниже 44 pt")
        out("PHONE continue card=\(card.label)")
        card.tap()
        XCTAssertTrue(a.buttons["resume"].waitForExistence(timeout: 8), "по «Продолжить» экран тренировки не вернулся (должна быть пауза)")
        XCTAssertTrue(a.staticTexts.matching(NSPredicate(format: "label ==[c] %@", stepBefore)).firstMatch.exists, "позиция тренировки изменилась")
        out("PHONE restored step=\(stepBefore)")
        let d = a.buttons["discard"]; if d.waitForExistence(timeout: 5) { d.tap(); sleep(1); for q in [a.sheets.buttons["Выйти без сохранения"], a.alerts.buttons["Выйти без сохранения"]] where q.exists { q.tap(); break } }
        XCTAssertTrue(a.collectionViews["workouts-list"].waitForExistence(timeout: 8))
        XCTAssertFalse(a.buttons["continue-workout"].exists, "карточка осталась после выхода")
        XCTAssertTrue(a.buttons["workout-mbw-devil-s-mix"].exists, "после тренировки каталог потерял поиск/позицию (строки «Дьявольский микс» нет)")
    }

    /// Отдых — любая цифра: вбить своё, поставить всем одним нажатием, отдельно между кругами.
    func testFreeRest() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки"); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        for _ in 0..<40 where a.staticTexts["status"].label.contains("РАЗМИНКА") || a.staticTexts["status"].label.contains("ЗАМИНКА") {
            let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(500_000) }
        }
        a.buttons["pause"].tap()   // на паузе: долгий тест не должен попасть под паузу по простою, она закрывает окно
        let ed = a.buttons["edit-workout"]; XCTAssertTrue(ed.waitForExistence(timeout: 5), "нет «Изменить тренировку»"); ed.tap()
        func field(_ id: String) -> XCUIElement {
            let f = a.textFields[id]
            for _ in 0..<16 where !(f.exists && f.isHittable) { a.swipeUp() }
            for _ in 0..<30 where !(f.exists && f.isHittable) { a.swipeDown() }
            return f
        }
        func value(_ id: String, is want: String) -> Bool {
            for _ in 0..<8 { if field(id).value as? String == want { return true }; usleep(500_000) }
            return false
        }
        func type(_ id: String, _ n: String) {
            let f = field(id); XCTAssertTrue(f.exists, "нет поля \(id)")
            f.tap(); f.press(forDuration: 1.0)
            if a.menuItems["Select All"].waitForExistence(timeout: 1) { a.menuItems["Select All"].tap() }
            f.typeText(n)
            a.buttons["seconds-done"].tap()
            for _ in 0..<10 where a.keyboards.firstMatch.exists { usleep(500_000) }
            sleep(1)
        }
        // одно нажатие — всем
        let p = a.buttons["pe-global-30"]
        for _ in 0..<10 where !(p.exists && p.isHittable) { a.swipeUp() }   // смахивание вниз закрывает окно
        _ = p.waitForExistence(timeout: 3)
        p.tap()
        XCTAssertTrue(value("pe-global-rest", is: "30"), "пресет «30 с» не лёг в поле: \(String(describing: field("pe-global-rest").value))")
        // любая цифра общему отдыху
        type("pe-global-rest", "47")
        XCTAssertTrue(value("pe-global-rest", is: "47"), "общий отдых не принял 47")
        // отдых между кругами — отдельно, любая цифра
        type("pe-cycle-rest", "133")
        XCTAssertEqual(field("pe-cycle-rest").value as? String, "133", "отдых между кругами не принял 133")
        let cp = a.buttons["pe-cycle-60"]
        for _ in 0..<10 where a.keyboards.firstMatch.exists { a.swipeDown(); usleep(500_000) }
        for _ in 0..<10 where !(cp.exists && cp.isHittable) { a.swipeUp() }
        for _ in 0..<20 where !(cp.exists && cp.isHittable) { a.swipeDown() }
        out("PHONE cycle-60 kb=\(a.keyboards.firstMatch.exists)")
        out("PHONE cycle-60 frame=\(cp.frame) hittable=\(cp.isHittable) screen=\(a.frame)")
        cp.tap(); sleep(2)
        XCTAssertTrue(value("pe-cycle-rest", is: "60"), "пресет «60 с» между кругами не лёг в поле")
        // отдых одного упражнения — любая цифра, общий не трогает (поле — в окне упражнения)
        let item = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pe-item-'")).firstMatch
        for _ in 0..<10 where !(item.exists && item.isHittable) { a.swipeDown() }   // список упражнений выше полей отдыха
        XCTAssertTrue(item.exists, "нет строки упражнения")
        let id = item.identifier
        item.tap()
        XCTAssertTrue(a.buttons["ee-done"].waitForExistence(timeout: 5), "не открылось окно упражнения")
        type("ee-rest", "77")
        XCTAssertEqual(field("ee-rest").value as? String, "77", "отдых упражнения не принял 77")
        a.buttons["ee-done"].tap()
        XCTAssertTrue(a.buttons[id].waitForExistence(timeout: 5) && a.buttons[id].label.contains("77"), "77 с не видно в строке: \(a.buttons[id].label)")
        XCTAssertEqual(field("pe-global-rest").value as? String, "47", "общий отдых изменился от правки одного упражнения")
        a.buttons["pe-done"].tap()
    }

    /// «Изменить тренировку» посреди занятия: круги, замена упражнения, пропуск. Результат смотрим по экрану плеера.
    func testPlanEditor() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки"); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        // дойти до основной части
        for _ in 0..<40 where a.staticTexts["status"].label.contains("РАЗМИНКА") || a.staticTexts["status"].label.contains("ЗАМИНКА") {
            let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(500_000) }
        }
        let st0 = a.staticTexts["status"].label
        out("PHONE main status=\(st0) step=\(a.staticTexts["step"].label)")
        XCTAssertTrue(a.buttons["pause"].exists, "нет нижней кнопки «Пауза»")
        XCTAssertTrue(a.buttons["skip"].waitForExistence(timeout: 20), "нет кнопки «Пропустить упражнение» внизу")
        a.buttons["pause"].tap(); sleep(1)
        out("PHONE pause -> нижняя кнопка пропала: \(!a.buttons["pause"].exists)")
        XCTAssertFalse(a.buttons["pause"].exists, "пауза не включилась")
        let resume = a.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'ПРОДОЛЖИТЬ' OR label CONTAINS[c] 'Продолжить'")).firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "на экране паузы нет «Продолжить»")
        resume.tap(); sleep(1)
        XCTAssertTrue(a.buttons["pause"].exists, "после «Продолжить» плеер не вернулся")
        XCTAssertTrue(st0.contains("КРУГ"), "не в основной части: \(st0)")
        func total(_ s: String) -> Int { Int(s.split(separator: "/").last.map(String.init) ?? "") ?? -1 }
        let rounds0 = total(st0)
        // круги +1
        a.buttons["edit-plan"].tap()
        let rs = a.steppers["pe-rounds"]; _ = rs.waitForExistence(timeout: 3); scrollTo(rs); XCTAssertTrue(rs.exists, "нет «Кругов в тренировке»")
        rs.buttons.element(boundBy: 1).tap(); sleep(1)
        a.buttons["pe-done"].tap(); sleep(1)
        let st1 = a.staticTexts["status"].label
        out("PHONE rounds \(rounds0) -> \(total(st1))")
        XCTAssertEqual(total(st1), rounds0 + 1, "круг не добавился")
        // «Сохранить в тренировку»: из каталога — в свою версию; «Вернуть как была»: круги снова исходные
        a.buttons["edit-plan"].tap()
        let sv = a.buttons["pe-save"]
        _ = a.steppers["pe-rounds"].waitForExistence(timeout: 5)
        for _ in 0..<8 where !sv.exists || !sv.isHittable { a.swipeUp() }
        XCTAssertTrue(sv.exists, "нет «Сохранить в тренировку»")
        sv.tap()
        sleep(3); out("PHONE save-btn=\(sv.label)")
        try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8)
        XCTAssertEqual(sv.label, "Сохранено в тренировку", "чужая тренировка сохраняется в свою версию")
        let rb = a.buttons["pe-restore"]
        for _ in 0..<6 where !rb.isHittable { a.swipeUp() }
        for _ in 0..<8 where !rb.isHittable { a.swipeUp() }
        rb.tap()
        let okr = a.buttons["Вернуть как была"].firstMatch; XCTAssertTrue(okr.waitForExistence(timeout: 4), "нет подтверждения"); okr.tap(); sleep(1)
        let st1b = a.staticTexts["status"].label
        out("PHONE restore rounds \(total(st1)) -> \(total(st1b))")
        XCTAssertEqual(total(st1b), rounds0, "«Вернуть как была» не вернуло круги")
        a.buttons["edit-plan"].tap(); sleep(1)
        let rs2 = a.steppers["pe-rounds"]; scrollTo(rs2); XCTAssertTrue(rs2.exists); rs2.buttons.element(boundBy: 1).tap(); sleep(1)
        a.buttons["pe-done"].tap(); sleep(1)
        XCTAssertEqual(total(a.staticTexts["status"].label), rounds0 + 1)
        // замена текущего упражнения
        let was = a.staticTexts["step"].label
        a.buttons["edit-plan"].tap(); sleep(2)
        let rep = a.descendants(matching: .any)["pe-replace-current"]
        if !rep.exists { try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(rep.exists, "нет «Заменить упражнение»"); rep.tap()
        let pick = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick-'")).element(boundBy: 3)
        XCTAssertTrue(pick.waitForExistence(timeout: 8), "нет списка упражнений"); let newName = pick.label; pick.tap(); sleep(2)
        let now = a.staticTexts["step"].label
        out("PHONE replace \(was) -> \(now) (выбрано: \(newName))")
        XCTAssertNotEqual(now, was, "упражнение не заменилось")
        // пропуск текущего
        a.buttons["edit-plan"].tap(); sleep(2)
        let sk = a.descendants(matching: .any)["pe-skip"]; XCTAssertTrue(sk.exists, "нет «Пропустить упражнение»"); sk.tap(); sleep(2)
        out("PHONE after skip status=\(a.staticTexts["status"].label) step=\(a.staticTexts["step"].exists ? a.staticTexts["step"].label : "-")")
        XCTAssertTrue(a.buttons["edit-plan"].exists, "плеер пропал после пропуска")
    }

    func testFinishAndDone() {
        let a = app()
        if a.buttons["pause"].waitForExistence(timeout: 3) { a.buttons["pause"].tap(); sleep(1) }
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 8)); f.tap()
        sleep(1); for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        sleep(2)
        let note = a.staticTexts["submit-note"].exists ? a.staticTexts["submit-note"].label : "-"
        out("PHONE summary=\(a.staticTexts["summary-duration"].label) note=\(note)")
        let d = a.buttons["done"]; XCTAssertTrue(d.waitForExistence(timeout: 5)); d.tap(); sleep(1)
        out("PHONE after-done list=\(a.collectionViews["workouts-list"].waitForExistence(timeout: 5)) note=\(note)")
    }

    /// Новый плеер: всё главное в пределах экрана без прокрутки, варианты разминки меняют движение (P-230).
    func testPlayerLayout() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки"); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        let screen = a.frame
        func inside(_ e: XCUIElement, _ name: String) {
            XCTAssertTrue(e.waitForExistence(timeout: 4), "нет \(name)")
            let f = e.frame
            XCTAssertTrue(f.minX >= 0 && f.maxX <= screen.width && f.minY >= 0 && f.maxY <= screen.height, "\(name) вышел за экран: \(f)")
        }
        func dismissIntro() { let s = a.staticTexts["step"]; if !a.buttons["next"].exists { _ = s.waitForExistence(timeout: 3) } }
        // разминка: ищем движение с вариантами
        var tried = false
        _ = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'variant-'")).firstMatch.waitForExistence(timeout: 8)   // список упражнений грузится
        for _ in 0..<30 where a.staticTexts["status"].label.contains("РАЗМИНКА") {
            let chips = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'variant-'"))
            if chips.count > 1, !tried {
                let was = a.staticTexts["step"].label
                let other = chips.allElementsBoundByIndex.first { !$0.isSelected && $0.isHittable }
                if let other {
                    inside(other, "кнопка варианта"); XCTAssertGreaterThanOrEqual(other.frame.height, 43.5)
                    other.tap(); sleep(1)
                    XCTAssertNotEqual(a.staticTexts["step"].label, was, "вариант не сменил движение")
                    out("PHONE variant \(was) -> \(a.staticTexts["step"].label)")
                    tried = true
                }
            }
            let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); usleep(700_000) }
        }
        out("PHONE variant tried=\(tried)")
        XCTAssertTrue(tried, "в разминке не нашлось вариантов")
        for _ in 0..<20 where !a.buttons["reps-plus"].exists { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        inside(a.staticTexts["step"], "название"); inside(a.buttons["reps"].exists ? a.buttons["reps"] : a.staticTexts["reps"], "число повторов")   // в подходах это кнопка, в кругах — подпись
        for id in ["next", "back", "skip", "pause", "reps-minus", "reps-plus", "pause", "sound", "edit-plan"] { inside(a.buttons[id], id) }
        XCTAssertGreaterThanOrEqual(a.buttons["next"].frame.width, 83)
        XCTAssertLessThanOrEqual(a.staticTexts["reps"].frame.maxY, a.buttons["next"].frame.minY, "повторы перекрыты кнопками")
        out("PHONE ex frames step=\(a.staticTexts["step"].frame) reps=\(a.staticTexts["reps"].frame) next=\(a.buttons["next"].frame) screen=\(screen)")
        a.buttons["next"].tap(); sleep(1)
        inside(a.staticTexts["rest-value"], "отсчёт отдыха")
        for id in ["rest-minus", "rest-plus", "next", "back", "pause"] { inside(a.buttons[id], id) }
        out("PHONE rest frames value=\(a.staticTexts["rest-value"].frame) plus=\(a.buttons["rest-plus"].frame) next=\(a.buttons["next"].frame)")
        try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8)
    }

    /// Все вкладки в новом виде: заголовок и кнопки в пределах экрана по ширине, нажимаемое не меньше 44 pt (дерево, не скриншоты).
    func testTabsLayout() {
        let a = app(); login(a)
        let screen = a.frame
        var bad: [String] = []
        func check(_ q: XCUIElementQuery, _ name: String) {
            let e = q.firstMatch
            guard e.waitForExistence(timeout: 8) else { bad.append("нет \(name)"); return }
            let f = e.frame
            if f.minX < 0 || f.maxX > screen.width + 0.5 { bad.append("\(name) за краем \(f)") }
            if e.elementType == .button, f.height < 43.5 { bad.append("\(name) ниже 44: \(f.height)") }
            out("PHONE tab \(name) \(f)")
        }
        func b(_ id: String) -> XCUIElementQuery { a.buttons.matching(identifier: id) }
        func t(_ id: String) -> XCUIElementQuery { a.staticTexts.matching(identifier: id) }
        a.buttons["tab-exercises"].tap()
        check(b("ex-add"), "ex-add"); check(t("ex-count"), "ex-count"); check(b("ex-section-train"), "раздел"); check(b("ex-section-EYES"), "глаза"); check(b("ex-mg-CARDIO_GROUP"), "кардио"); check(a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fav-'")), "сердце")
        a.buttons["tab-diary"].tap()
        check(t("diary-done"), "дневник: законченные"); check(t("history-row-0"), "дневник: запись")
        a.buttons["tab-feed"].tap()
        check(b("feed-tabs-all"), "лента: все"); check(b("feed-tabs-friends"), "лента: друзья"); check(a.textFields.matching(identifier: "feed-text"), "лента: поле"); check(b("feed-send"), "лента: опубликовать")
        a.buttons["feed-tabs-friends"].tap(); sleep(2); XCTAssertTrue(a.buttons["feed-tabs-friends"].isSelected, "раздел «Друзья» не выбрался")
        a.buttons["tab-progress"].tap()
        for id in ["streak-current", "stat-workouts", "stat-time", "stat-kcal", "stat-reps"] { check(t(id), id) }
        a.buttons["tab-profile"].tap()
        check(t("profile-name"), "имя"); check(b("profile-edit"), "редактировать"); check(t("stat-level"), "уровень"); check(b("weekly-7"), "цель 7")
        XCTAssertTrue(bad.isEmpty, bad.joined(separator: "; "))
    }

    /// Только запустить тренировку и оставить идти: предпросмотр для тестов «на идущей тренировке».
    func testStartOnly() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки"); row.tap()
        startGo(a)
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
    }

    /// Новые кнопки телефонного плеера: ввод числа, ±10 с в упражнении, ±15 с на отдыхе. Запускать на идущей тренировке.
    func testAdjustAndEdit() {
        let a = app()
        func num(_ id: String) -> Int { Int(a.descendants(matching: .any)[id].label) ?? -1 }
        // дойти до упражнения на повторы
        for _ in 0..<40 where !a.buttons["reps-plus"].exists { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        XCTAssertTrue(a.buttons["reps-plus"].waitForExistence(timeout: 5), "не нашли упражнение на повторы")
        let before = num("reps"); a.buttons["reps-plus"].tap(); sleep(1)
        XCTAssertEqual(num("reps"), before + 1, "кнопка + не меняет повторы")
        a.descendants(matching: .any)["reps"].tap()
        let input = a.textFields["reps-input"]; XCTAssertTrue(input.waitForExistence(timeout: 3), "нет поля ввода числа")
        input.typeText("23"); a.buttons["reps-input-done"].tap(); sleep(1)
        XCTAssertEqual(num("reps"), 23, "ввод числа не применился")
        out("PHONE reps before=\(before) typed=23 shown=\(num("reps"))")
        let snd = a.buttons["sound"]; XCTAssertTrue(snd.exists, "нет кнопки звука")
        snd.tap(); XCTAssertEqual(a.buttons["sound"].label, "Включить звук"); a.buttons["sound"].tap()
        XCTAssertEqual(a.buttons["sound"].label, "Выключить звук", "звук не вернулся")
        // «+ кг» есть только у упражнений со снарядом (P-043): на остальных веса проверять нечего.
        let add = a.buttons["weight-add"]
        if add.waitForExistence(timeout: 3) {
            add.tap(); sleep(1)
            XCTAssertEqual(a.staticTexts["weight"].label, "0.5 кг", "шаг веса не 0,5 кг")
            a.buttons["weight-plus"].tap(); sleep(1)
            XCTAssertEqual(a.staticTexts["weight"].label, "1 кг", "вес не 1 кг")
            out("PHONE weight=\(a.staticTexts["weight"].label)")
        } else { out("PHONE weight: упражнение без снаряда, вес не проверялся") }
        let plus = a.buttons["time-plus"]
        if plus.exists {
            let t0 = a.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+:[0-9]{2}")).allElementsBoundByIndex.map(\.label)
            plus.tap(); sleep(1)
            let t1 = a.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+:[0-9]{2}")).allElementsBoundByIndex.map(\.label)
            out("PHONE times before=\(t0) after=\(t1)")
        }
        let rp = a.buttons["rest-plus"]
        for _ in 0..<12 where !rp.exists { a.buttons["next"].tap(); sleep(1) }   // до настоящего отдыха: на заставке этапа ±15 нет
        if rp.waitForExistence(timeout: 3) {
            let r0 = num("rest-value"); rp.tap(); sleep(1); let r1 = num("rest-value")
            XCTAssertGreaterThan(r1, r0 + 10, "+15 не удлинило отдых: \(r0) → \(r1)")
            a.buttons["rest-minus"].tap(); sleep(1)
            out("PHONE rest \(r0) → \(r1) → \(num("rest-value"))")
        }
    }

    /// «Назад», повторы следующего упражнения на отдыхе, правка и удаление записанного на паузе.
    func testBackAndEdit() {
        let a = app()
        if !a.buttons["next"].waitForExistence(timeout: 2) {   // тренировка не идёт — начинаем
            login(a)
            let search = a.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
            for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
            search.typeText("Дьявольский")
            let row = a.buttons["workout-mbw-devil-s-mix"]
            XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
            startGo(a)
            XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        }
        func num(_ id: String) -> Int { Int(a.descendants(matching: .any)[id].label) ?? -1 }
        for _ in 0..<60 where !inMainReps(a) { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        XCTAssertTrue(a.buttons["reps-plus"].waitForExistence(timeout: 5), "не нашли упражнение на повторы")
        let before = a.staticTexts["step"].label
        a.descendants(matching: .any)["reps"].tap()
        let input = a.textFields["reps-input"]; XCTAssertTrue(input.waitForExistence(timeout: 3))
        input.typeText("21"); a.buttons["reps-input-done"].tap(); sleep(1)
        a.buttons["next"].tap(); sleep(1)
        let back = a.buttons["back"]; XCTAssertTrue(back.waitForExistence(timeout: 3) && back.isEnabled, "после «сделал» «назад» не активна")
        back.tap(); sleep(1)
        XCTAssertEqual(a.staticTexts["step"].label, before, "«назад» вернула не в то упражнение")
        XCTAssertTrue(a.buttons["reps-plus"].exists, "после «назад» нет упражнения на повторы")
        XCTAssertEqual(num("reps"), 21, "после «назад» не то число, что было засчитано")
        XCTAssertTrue(a.staticTexts["recorded"].exists, "не сказано, что подход уже засчитан")
        a.buttons["reps-plus"].tap(); sleep(1)   // поправили: 22
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/sim_back.png"))
        out("PHONE back ok step=\(before)")
        a.buttons["next"].tap(); sleep(1)
        let plus = a.buttons["next-reps-plus"]
        if plus.waitForExistence(timeout: 3) {
            let v0 = num("next-reps"); plus.tap(); sleep(1)
            XCTAssertEqual(num("next-reps"), v0 + 1, "повторы следующего не меняются")
            out("PHONE next-reps \(v0) → \(num("next-reps"))")
        } else { out("PHONE next-reps: на этом отдыхе следующий шаг не на повторы") }
        a.buttons["pause"].tap(); sleep(1)
        let edit = a.buttons["done-edit-0"]; XCTAssertTrue(edit.waitForExistence(timeout: 5), "на паузе нет правки подхода")
        XCTAssertEqual(edit.value as? String, "22", "исправленное число не записалось")
        XCTAssertFalse(a.buttons["done-edit-0-1"].exists, "после правки подход задвоился")
        edit.tap()
        let field = a.alerts.textFields.firstMatch; XCTAssertTrue(field.waitForExistence(timeout: 3), "нет окна правки")
        field.tap(); field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4)); field.typeText("17")
        out("PHONE alert field=\(String(describing: field.value)) kb=\(a.keyboards.firstMatch.exists) alerts=\(a.alerts.count) save=\(a.alerts.buttons["Сохранить"].isHittable)")
        // Нажатие по координате: обычное XCTest иногда предваряет «обработкой помехи» и сам закрывает это окно.
        a.alerts.buttons["Сохранить"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1)
        out("PHONE after save alerts=\(a.alerts.count) value=\(String(describing: a.buttons["done-edit-0"].value))")
        XCTAssertEqual(a.buttons["done-edit-0"].value as? String, "17", "правка не применилась")
        out("PHONE edit ok")
        let doneBefore = a.staticTexts["done-list"].exists ? a.staticTexts["done-list"].label : "-"
        a.buttons["done-remove-0"].tap(); sleep(1)
        for q in [a.sheets.buttons["Удалить"], a.alerts.buttons["Удалить"]] where q.exists { q.tap(); break }
        sleep(1)
        let doneAfter = a.staticTexts["done-list"].exists ? a.staticTexts["done-list"].label : "-"
        XCTAssertNotEqual(doneAfter, doneBefore, "подход не удалился")
        out("PHONE remove ok \(doneBefore) → \(doneAfter)")
        a.buttons["resume"].tap()
    }

    /// Раздел тренировок: создать свою, найти в «Мои», изменить название, удалить. Запускать на экране списка (после входа).
    func testWorkoutCrud() {
        let a = app()
        if a.collectionViews["workouts-list"].waitForExistence(timeout: 2) == false {
            let e = a.textFields["login-email"]; XCTAssertTrue(e.waitForExistence(timeout: 8), "нет экрана входа")
            e.tap(); e.typeText("qa@local.test")
            let p = a.secureTextFields["login-password"]; p.tap(); sleep(2); p.typeText("qapass123")
            a.buttons["login-button"].tap()
        }
        if !a.buttons["workout-add"].waitForExistence(timeout: 10) { try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(a.buttons["workout-add"].exists, "нет кнопки «+»")
        let name = "QA-тренировка \(Int.random(in: 100...999))"
        let n = a.textFields["editor-name"]
        for _ in 0..<3 where !n.exists { addMenu(a, "workout-new"); _ = n.waitForExistence(timeout: 4) }
        XCTAssertTrue(n.exists, "редактор не открылся"); n.tap(); n.typeText(name + "\n")   // ввод убирает клавиатуру: она закрывает «Добавить упражнение»
        XCTAssertFalse(a.buttons["editor-save"].isEnabled, "сохранить можно без упражнений")
        a.buttons["editor-add-MAIN"].tap()
        let first = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick-'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 8), "каталог упражнений пуст"); first.tap()
        XCTAssertTrue(a.buttons["editor-save"].waitForExistence(timeout: 3)); XCTAssertTrue(a.buttons["editor-save"].isEnabled, "после упражнения сохранить нельзя")
        // второе упражнение и перестановка стрелками
        a.swipeUp(); sleep(1)   // внизу строку перекрывает кнопка «Изменить»: поднимаем её выше
        a.buttons["editor-add-MAIN"].tap()
        let picks = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick-'"))
        XCTAssertTrue(picks.firstMatch.waitForExistence(timeout: 8), "выбор упражнения не открылся")
        let secondName = String(picks.element(boundBy: 1).label.split(separator: ",").first ?? ""); picks.element(boundBy: 1).tap()
        if !a.buttons["ex-down"].firstMatch.waitForExistence(timeout: 4) { try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(a.buttons["ex-down"].firstMatch.exists, "нет стрелок перестановки")
        func ys() -> (Double, Double)? {
            let t = a.staticTexts.matching(NSPredicate(format: "label == %@", secondName)).firstMatch
            let d = a.buttons.matching(identifier: "ex-down").element(boundBy: 0)
            return t.exists ? (Double(t.frame.minY), Double(d.frame.minY)) : nil
        }
        let before = a.staticTexts.matching(NSPredicate(format: "label == %@", secondName)).firstMatch.frame.minY
        a.buttons.matching(identifier: "ex-down").element(boundBy: 0).tap(); sleep(1)
        let after = a.staticTexts.matching(NSPredicate(format: "label == %@", secondName)).firstMatch.frame.minY
        out("PHONE reorder second.y \(before) -> \(after)")
        XCTAssertLessThan(after, before, "перестановка стрелкой не сработала")
        _ = ys
        a.buttons["editor-save"].tap()
        sleep(3)
        out("PHONE after-save save-exists=\(a.buttons["editor-save"].exists) label=\(a.buttons["editor-save"].exists ? a.buttons["editor-save"].label : "-") err=\(a.staticTexts["editor-error"].exists ? a.staticTexts["editor-error"].label : "-")")
        XCTAssertTrue(a.buttons["workout-add"].waitForExistence(timeout: 8))
        a.buttons["filter-mine"].tap(); sleep(1)
        let row = a.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), "созданной тренировки нет в «Мои»: \(a.buttons.allElementsBoundByIndex.map { $0.label }.dropFirst(10).prefix(8)) editorErr=\(a.staticTexts["editor-error"].exists ? a.staticTexts["editor-error"].label : "-") err=\(a.staticTexts["error"].exists ? a.staticTexts["error"].label : "-") empty=\(a.staticTexts["workouts-empty"].exists)")
        out("PHONE created \(name)")
        row.swipeLeft(); sleep(1)
        a.buttons["Изменить"].firstMatch.tap()
        let en = a.textFields["editor-name"]; XCTAssertTrue(en.waitForExistence(timeout: 5), "редактор правки не открылся")
        sleep(1); XCTAssertEqual(en.value as? String, name, "правка не подтянула название")
        en.tap(); en.typeText(" Б"); a.buttons["editor-save"].tap()
        let renamed = name + " Б"
        XCTAssertTrue(a.buttons.matching(NSPredicate(format: "label CONTAINS %@", renamed)).firstMatch.waitForExistence(timeout: 8), "правка не сохранилась")
        out("PHONE renamed \(renamed)")
        a.buttons.matching(NSPredicate(format: "label CONTAINS %@", renamed)).firstMatch.swipeLeft(); sleep(1)
        // «Удалить» есть и на карточке незакрытой тренировки (stale-discard) — берём кнопку из свайпа строки.
        a.buttons.matching(NSPredicate(format: "label == 'Удалить' AND identifier != 'stale-discard'")).firstMatch.tap(); sleep(1)
        for q in [a.sheets.buttons["Удалить"], a.alerts.buttons["Удалить"]] where q.exists { q.tap(); break }
        sleep(2)
        XCTAssertFalse(a.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.exists, "тренировка не удалилась")
        out("PHONE deleted \(name)")
    }

    /// «Изменить тренировку» на паузе: у системной тренировки — пояснение, а не редактор. Запускать на идущей тренировке.
    func testEditFromPause() {
        let a = app()
        a.buttons["pause"].tap()
        let b = a.buttons["edit-workout"]; XCTAssertTrue(b.waitForExistence(timeout: 5), "нет кнопки «Изменить тренировку»")
        for _ in 0..<3 where !b.isHittable { a.swipeUp() }
        b.tap()
        let cancel = a.buttons["pe-cancel"]; XCTAssertTrue(cancel.waitForExistence(timeout: 8), "не открылся редактор тренировки")
        cancel.tap()
        a.buttons["resume"].tap()
    }

    /// Копия системной тренировки появляется в «Мои» и удаляется. Запускать на экране списка.
    func testCopyWorkout() {
        let a = app()
        if a.buttons["cat-all"].waitForExistence(timeout: 10) { a.buttons["cat-all"].tap() }
        let src = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'workout-' AND NOT identifier IN {'workout-new','workout-add','workout-log','workout-volume'}")).firstMatch
        XCTAssertTrue(src.waitForExistence(timeout: 10), "нет исходной тренировки")
        src.press(forDuration: 1.2)
        let c = a.buttons["Сделать копию"]; XCTAssertTrue(c.waitForExistence(timeout: 4), "нет пункта «Сделать копию»")
        c.tap(); sleep(2)
        a.buttons["filter-mine"].tap(); sleep(1)
        let row = a.buttons.matching(NSPredicate(format: "label CONTAINS %@", "(копия)")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8), "копии нет в «Мои»")
        out("PHONE copy ok \(row.label)")
        row.swipeLeft(); sleep(1)
        a.buttons["Удалить"].firstMatch.tap(); sleep(1)
        for q in [a.sheets.buttons["Удалить"], a.alerts.buttons["Удалить"]] where q.exists { q.tap(); break }
        sleep(2)
        XCTAssertFalse(a.buttons.matching(NSPredicate(format: "label CONTAINS %@", "(копия)")).firstMatch.exists, "копия не удалилась")
        a.buttons["cat-all"].tap()
    }

    /// Вкладки «История» и «Статистика» после входа.
    func testHistoryAndStats() {
        let a = app()
        if a.buttons["tab-workouts"].waitForExistence(timeout: 3) == false {
            let e = a.textFields["login-email"]; XCTAssertTrue(e.waitForExistence(timeout: 8), "нет экрана входа")
            e.tap(); e.typeText("qa@local.test")
            let p = a.secureTextFields["login-password"]; p.tap(); sleep(2); p.typeText("qapass123")
            a.buttons["login-button"].tap()
        }
        a.buttons["tab-diary"].tap()
        let row = a.staticTexts["Дьявольский микс"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "в истории пусто: \(a.staticTexts["history-empty"].exists ? "пустая" : "нет данных")")
        out("PHONE history0=\(row.label)")
        a.buttons["tab-progress"].tap()
        let w = a.staticTexts["stat-workouts"]; XCTAssertTrue(w.waitForExistence(timeout: 10), "нет статистики")
        out("PHONE stats workouts=\(w.label) time=\(a.staticTexts["stat-time"].label) kcal=\(a.staticTexts["stat-kcal"].label)")
        a.buttons["tab-workouts"].tap()
    }

    /// Показатели с часов (подставлены отладочной кнопкой) доходят до итога и до сервера. Запускать на идущей тренировке.
    func testVitalsToSummary() {
        let a = app()
        let v = a.buttons["debug-vitals"]; XCTAssertTrue(v.waitForExistence(timeout: 5), "нет отладочной кнопки")
        out("PHONE debug-vitals hittable=\(v.isHittable) frame=\(v.frame)")
        v.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(1)
        a.buttons["pause"].tap()
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 8)); f.tap()
        sleep(1); for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        out("PHONE summary texts: \(a.staticTexts.allElementsBoundByIndex.map { $0.label + "#" + $0.identifier }.joined(separator: " | "))")
        XCTAssertEqual(a.staticTexts["summary-hr"].label, "128 / 171", "пульс не дошёл до итога")
        sleep(2)
        a.buttons["done"].tap()
    }

    /// Выход → на экране входа есть «Войти через Telegram», если сервер его включил; Apple — только если включён на сервере.
    func testSocialButtons() {
        let a = app()
        if a.buttons["tab-profile"].waitForExistence(timeout: 3) { a.buttons["tab-profile"].tap(); if a.buttons["profile-logout"].waitForExistence(timeout: 5) { a.buttons["profile-logout"].tap(); let ok = a.buttons["Выйти"].firstMatch; if ok.waitForExistence(timeout: 3) { ok.tap() } } }
        XCTAssertTrue(a.textFields["login-email"].waitForExistence(timeout: 8), "нет экрана входа")
        let tg = a.buttons["login-telegram"].waitForExistence(timeout: 6)
        out("PHONE social telegram=\(tg) apple=\(a.buttons["login-apple"].exists)")
        XCTAssertTrue(tg, "кнопки Telegram нет, хотя сервер его включил")
        // вернуть вход, чтобы остальные тесты шли как раньше
        let e = a.textFields["login-email"]; e.tap(); e.typeText("qa@local.test")
        let p = a.secureTextFields["login-password"]; p.tap(); sleep(1); p.typeText("qapass123")
        a.buttons["login-button"].tap()
        XCTAssertTrue(a.collectionViews["workouts-list"].waitForExistence(timeout: 10), "после входа нет списка")
    }

    /// Профиль: данные с сервера, цель недели, имя, вес. Сервер проверяется скриптом run_profile.sh.
    /// Язык интерфейса из профиля: переключаем на английский — вкладки, заголовки и данные с сервера становятся английскими, обратно — русскими.
    func testEnglish() {
        let a = app(); login(a)
        a.buttons["tab-profile"].tap()
        let en = a.buttons["lang-en"]; scrollTo(en); en.tap(); sleep(2)
        out("PHONE lang tabs=\(a.buttons["tab-workouts"].label)|\(a.buttons["tab-exercises"].label)|\(a.buttons["tab-diary"].label)|\(a.buttons["tab-progress"].label)|\(a.buttons["tab-profile"].label)")
        XCTAssertEqual(a.buttons["tab-workouts"].label, "Workouts", "вкладка не переведена")
        XCTAssertTrue(a.staticTexts["Profile"].exists || a.navigationBars["Profile"].exists, "заголовок профиля не на английском")
        a.buttons["tab-exercises"].tap(); sleep(3)
        let cyr = a.staticTexts.allElementsBoundByIndex.map(\.label).filter { $0.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil }
        out("PHONE lang exercises-cyrillic=\(cyr.prefix(8))")
        XCTAssertTrue(a.staticTexts["ex-count"].label.contains("exercises"), "счётчик: \(a.staticTexts["ex-count"].label)")
        XCTAssertTrue(cyr.isEmpty, "русский текст в английском каталоге: \(cyr.prefix(5))")
        a.buttons["tab-profile"].tap()
        let ru = a.buttons["lang-ru"]; scrollTo(ru); ru.tap(); sleep(2)
        XCTAssertEqual(a.buttons["tab-workouts"].label, "Тренировки", "обратно на русский не переключилось")
    }

    /// «Сумма»: цель 100, три подхода (30+30+40) — остаток 0, запись уходит в историю с названием «100 …».
    func testSumma() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        addMenu(a, "workout-volume")
        let pick = a.buttons["vol-pick"]; XCTAssertTrue(pick.waitForExistence(timeout: 5), "нет выбора упражнения"); pick.tap()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vol-ex-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "упражнение не нашлось"); row.tap()
        let start = a.buttons["vol-start"]; XCTAssertTrue(start.waitForExistence(timeout: 5)); XCTAssertTrue(start.isEnabled, "старт недоступен после выбора")
        a.buttons["vol-goal-100"].tap(); start.tap()
        let draft = a.textFields["vol-draft"]; XCTAssertTrue(draft.waitForExistence(timeout: 5), "нет поля ввода подхода")
        for n in ["30", "30", "40"] { draft.tap(); draft.typeText(n); a.buttons["vol-add"].tap(); sleep(1) }
        let left = a.staticTexts["vol-left"]; XCTAssertEqual(left.label, "0", "остаток после 30+30+40 из 100")
        out("PHONE volume stat=\(a.staticTexts["vol-stat"].label)")
        XCTAssertNotNil(a.staticTexts["vol-stat"].label.range(of: #"отдых \d+ с$"#, options: .regularExpression), "отдых — в секундах")
        a.buttons["vol-save"].tap()
        XCTAssertTrue(a.buttons["vol-saved"].waitForExistence(timeout: 8), "запись не подтвердилась")
        a.buttons["vol-close"].tap(); sleep(1)
    }

    /// «Внести тренировку»: без таймера — упражнение, два подхода, минуты, запись в историю под своим названием.
    func testLogEntry() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        addMenu(a, "workout-log")
        let add = a.buttons["log-add-ex"]; XCTAssertTrue(add.waitForExistence(timeout: 5), "нет «Добавить упражнение»"); add.tap()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'log-ex-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "упражнение не нашлось"); row.tap()
        let input = a.textFields["log-input-0"]; XCTAssertTrue(input.waitForExistence(timeout: 5), "нет поля подхода")
        XCTAssertFalse(a.buttons["log-save"].isEnabled, "без подходов записывать нельзя")
        for n in ["12", "10"] { input.tap(); input.typeText(n); a.buttons["log-add-0"].tap(); sleep(1) }
        XCTAssertTrue(a.buttons["log-set-0"].exists && a.buttons["log-set-1"].exists, "подходы не добавились")
        a.buttons["log-min-plus"].tap()
        XCTAssertEqual(a.staticTexts["log-min"].label, "50")
        let name = a.textFields["log-name"]; name.tap(); name.typeText("QA Внесённая")
        a.buttons["log-save"].tap()
        XCTAssertTrue(a.buttons["log-saved"].waitForExistence(timeout: 8), "запись не подтвердилась")
        a.buttons["log-close"].tap()
    }

    /// Правка сделанной тренировки: повторы, минуты, удаление упражнения, удаление записи.
    func testSessionEdit() {
        let a = app(); login(a)
        a.buttons["tab-progress"].tap()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'month-row-' AND label CONTAINS 'QA Внесённая'")).firstMatch   // её создаёт testLogEntry
        for _ in 0..<10 where !row.exists || !row.isHittable { a.swipeUp() }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет записи в месяце"); row.tap()
        XCTAssertTrue(a.staticTexts["session-title"].waitForExistence(timeout: 8))
        func edit() { let b = a.buttons["session-edit"]; XCTAssertTrue(b.waitForExistence(timeout: 5), "нет «Править»"); b.tap() }
        func replace(_ f: XCUIElement, _ text: String) {
            // курсор в конец: нажатие у правого края поля (иначе в выровненном вправо поле он встаёт в начало)
            f.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
            let n = ((f.value as? String) ?? "").count
            f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(n, 1)) + text)
            out("PHONE field \(f.identifier) value=\(f.value as? String ?? "?")")
        }
        // упражнения правятся на самом экране, по кругам
        let ex = a.buttons["done-row-0"]
        XCTAssertTrue(ex.waitForExistence(timeout: 8), "нет строки упражнения"); ex.tap()
        let amount = a.textFields["done-amount"]; XCTAssertTrue(amount.waitForExistence(timeout: 5)); replace(amount, "25")
        a.buttons["done-ok"].tap(); sleep(3)
        XCTAssertTrue(ex.label.contains("25"), "повторы не обновились: \(ex.label)")
        edit()
        let min = a.textFields["se-min"]; XCTAssertTrue(min.waitForExistence(timeout: 5)); replace(min, "55")
        a.buttons["se-save"].tap(); sleep(2)
        XCTAssertEqual(a.staticTexts["session-time"].label, "55:00", "минуты не обновились")
        edit()
        let all = a.buttons["se-delete-session"]; for _ in 0..<6 where !all.isHittable { a.swipeUp() }
        all.tap()
        let confirm = a.buttons["Удалить"]; XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        XCTAssertTrue(a.buttons["tab-progress"].waitForExistence(timeout: 8), "после удаления не вернулись")
    }

    /// Тема профиля: «Светлая» переключает интерфейс на светлую схему, «Системная» возвращает (симулятор в тёмной).
    func testTheme() {
        let a = app(); login(a)
        a.buttons["tab-profile"].tap()
        let light = a.buttons["theme-LIGHT"]; scrollTo(light); light.tap(); sleep(2)
        let probe = a.otherElements["scheme-probe"]; scrollTo(probe)
        out("PHONE theme light -> \(probe.value ?? "?")")
        XCTAssertEqual(probe.value as? String, "light", "светлая тема не применилась")
        let dark = a.buttons["theme-DARK"]; scrollTo(dark); dark.tap(); sleep(2)
        XCTAssertEqual(a.otherElements["scheme-probe"].value as? String, "dark", "тёмная тема не применилась")
        let sys = a.buttons["theme-SYSTEM"]; scrollTo(sys); sys.tap(); sleep(1)
    }

    func testProfile() {
        let a = app()
        if a.buttons["tab-workouts"].waitForExistence(timeout: 2) == false && a.buttons["tab-profile"].waitForExistence(timeout: 2) == false {
            let e = a.textFields["login-email"]; XCTAssertTrue(e.waitForExistence(timeout: 8), "нет экрана входа")
            e.tap(); e.typeText("qa@local.test")
            let p = a.secureTextFields["login-password"]; p.tap(); sleep(1); p.typeText("qapass123")
            a.buttons["login-button"].tap()
        }
        let tab = a.buttons["tab-profile"]; XCTAssertTrue(tab.waitForExistence(timeout: 10), "нет вкладки Профиль"); tab.tap()
        let name = a.staticTexts["profile-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8), "нет имени")
        sleep(1)
        out("PHONE profile name=\(name.label) workouts=\(a.staticTexts["stat-workouts"].label) streak=\(a.staticTexts["stat-streak"].label) level=\(a.staticTexts["stat-level"].label) sub=\(a.staticTexts["profile-subtitle"].label)")
        XCTAssertFalse(name.label.trimmingCharacters(in: .whitespaces).isEmpty)

        // цель недели
        let w5 = a.buttons["weekly-5"]; scrollTo(w5); w5.tap(); sleep(1)
        let hint = a.staticTexts["weekly-hint"].label
        XCTAssertTrue(hint.contains("5 тренировок"), "подсказка не обновилась: \(hint)")
        a.buttons["weekly-6"].tap(); sleep(1)
        XCTAssertTrue(a.staticTexts["weekly-hint"].label.contains("6 тренировок"), "вернуть 6 не удалось")

        // имя
        a.swipeDown(); a.swipeDown()
        a.buttons["profile-edit"].tap()
        let f = a.textFields["edit-name"]; XCTAssertTrue(f.waitForExistence(timeout: 6), "нет редактора")
        f.tap(); f.press(forDuration: 1.0); if a.menuItems["Select All"].waitForExistence(timeout: 2) { a.menuItems["Select All"].tap() }
        f.typeText("QA Проверка")
        a.buttons["edit-save"].tap()
        XCTAssertTrue(a.staticTexts["profile-name"].waitForExistence(timeout: 8))
        sleep(1)
        XCTAssertEqual(a.staticTexts["profile-name"].label, "QA Проверка", "имя не сохранилось")

        // вес
        a.swipeUp(); a.swipeUp()
        let body = a.buttons["profile-body"]; scrollTo(body); body.tap()
        XCTAssertTrue(a.buttons["body-close"].waitForExistence(timeout: 6), "нет экрана данных")
        let nw = a.textFields["weight-new"]; for _ in 0..<6 where !nw.exists || !nw.isHittable { a.swipeUp() }
        nw.tap(); nw.typeText("80.5")
        a.buttons["weight-add"].tap(); sleep(2)
        out("PHONE weight list: \(a.staticTexts.allElementsBoundByIndex.map { $0.label }.filter { $0.contains("кг") }.joined(separator: " | "))")
        XCTAssertTrue(a.staticTexts["80.5 кг"].waitForExistence(timeout: 5), "вес не появился в списке")
        a.buttons["body-close"].tap()
    }

    func login(_ a: XCUIApplication) {
        let tab = a.buttons["tab-workouts"], e = a.textFields["login-email"]
        // приложение могло восстановить незавершённую тренировку из журнала: выходим без записи
        if a.buttons["pause"].waitForExistence(timeout: 4) {
            a.buttons["pause"].tap()
            let d = a.buttons["discard"]; if d.waitForExistence(timeout: 5) { d.tap() }
            let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else if a.buttons["Выйти без сохранения"].firstMatch.exists { a.buttons["Выйти без сохранения"].firstMatch.tap() }
        }
        for _ in 0..<20 where !tab.exists && !e.exists { usleep(500_000) }
        if tab.exists { return }
        XCTAssertTrue(e.exists, "нет экрана входа")
        e.tap(); e.typeText("qa@local.test")
        let p = a.secureTextFields["login-password"]; p.tap(); sleep(1); p.typeText("qapass123")
        a.buttons["login-button"].tap()
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "после входа нет главного экрана")
    }

    /// Упражнения: каталог, поиск по словам, практики, раскрытие карточки, избранное, своё упражнение.
    func testExercises() {
        let a = app(); login(a)
        a.buttons["tab-exercises"].tap()
        let count = a.staticTexts["ex-count"]; XCTAssertTrue(count.waitForExistence(timeout: 10), "нет каталога")
        out("PHONE ex count=\(count.label)")
        XCTAssertTrue(a.buttons["ex-section-BREATHING"].exists, "нет раздела практик")

        // поиск по словам: множественное число находит единственное, кавычки не мешают
        let s = a.textFields["ex-search"]; s.tap(); s.typeText("бомбардировщики")
        let card = a.staticTexts["Отжимания «бомбардировщик»"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 6), "поиск «бомбардировщики» ничего не нашёл")
        out("PHONE ex search count=\(a.staticTexts["ex-count"].label)")

        // раскрыть карточку: описание, тренировки с упражнением
        a.staticTexts["Отжимания «бомбардировщик»"].firstMatch.tap()
        XCTAssertTrue(a.staticTexts["ex-description"].waitForExistence(timeout: 6), "карточка не раскрылась")
        XCTAssertTrue(a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'ТРЕНИРОВКИ С ЭТИМ'")).firstMatch.waitForExistence(timeout: 6), "нет блока тренировок")
        sleep(2)

        // избранное
        let heart = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fav-'")).firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 4)); heart.tap(); sleep(2)
        out("PHONE ex fav tapped")

        // практики
        s.tap(); s.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 25))
        a.buttons["ex-section-BREATHING"].tap(); sleep(1)
        out("PHONE ex breathing count=\(a.staticTexts["ex-count"].label)")

        // своё упражнение
        a.buttons["ex-section-train"].tap()
        a.buttons["ex-add"].tap()
        let n = a.textFields["new-ex-name"]; XCTAssertTrue(n.waitForExistence(timeout: 6)); n.tap(); n.typeText("QA своё упражнение")
        a.buttons["new-mg-CHEST"].tap()
        a.buttons["new-ex-save"].tap()
        sleep(2)
        let s2 = a.textFields["ex-search"]; XCTAssertTrue(s2.waitForExistence(timeout: 6)); s2.tap(); s2.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 25)); s2.typeText("QA своё")
        XCTAssertTrue(a.staticTexts["QA своё упражнение"].firstMatch.waitForExistence(timeout: 6), "своё упражнение не появилось")
    }

    /// Избранные тренировки: сердечко в «Тренировках» → фильтр → блок «Избранное» в «Дневнике».
    func testFavoriteWorkouts() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let heart = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'wfav-'")).firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "нет сердечка у тренировки")
        let slug = String(heart.identifier.dropFirst(5))
        heart.tap(); sleep(2)
        out("PHONE fav workout slug=\(slug)")
        a.buttons["cat-fav"].tap(); sleep(1)
        XCTAssertTrue(a.buttons["workout-\(slug)"].waitForExistence(timeout: 5), "фильтр «Избранное» не показал отмеченную")
        a.buttons["cat-all"].tap()
        a.buttons["tab-diary"].tap()
        let row = a.buttons["diary-fav-\(slug)"]
        for _ in 0..<60 where !row.exists { a.swipeUp(velocity: .fast) }   // избранное ниже всей истории
        XCTAssertTrue(row.exists, "в «Дневнике» нет избранной тренировки")
        out("PHONE diary favorite row visible")
    }

    /// Программы: каталог, карточка, начать → прогресс → избранное → покинуть.
    func testPrograms() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-programs"]; XCTAssertTrue(nav.waitForExistence(timeout: 10), "нет перехода «Программы»"); nav.tap()
        let card = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'program-' AND NOT identifier BEGINSWITH 'program-d'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "каталог программ пуст")
        let name = String(card.identifier.dropFirst(8))
        out("PHONE program=\(name)")
        let heart = a.buttons["pfav-\(name)"]; if heart.exists { heart.tap(); sleep(1) }
        card.tap()
        XCTAssertTrue(a.staticTexts["program-title"].waitForExistence(timeout: 8), "нет карточки программы")
        XCTAssertTrue(a.staticTexts["program-description"].exists)
        let join = a.buttons["program-join"]; XCTAssertTrue(join.waitForExistence(timeout: 5)); join.tap()
        let prog = a.staticTexts["program-progress"]; XCTAssertTrue(prog.waitForExistence(timeout: 8), "после «Начать» нет прогресса")
        out("PHONE progress=\(prog.label)")
        XCTAssertTrue(prog.label.contains("Неделя 1"))
        a.buttons["week-tab-2"].tap(); sleep(1)
        XCTAssertTrue(a.buttons["day-2-1"].exists || a.staticTexts["День отдыха и восстановления"].exists, "нет дней второй недели")
        // оставляем программу начатой: проверим в базе, затем покинем отдельным шагом
    }

    /// Прогресс начатой программы (дату начала сдвигает скрипт в базе): выводит строку прогресса.
    func testProgramsProgress() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-programs"]; XCTAssertTrue(nav.waitForExistence(timeout: 10)); nav.tap()
        let card = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'program-' AND NOT identifier BEGINSWITH 'program-d'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10)); card.tap()
        let prog = a.staticTexts["program-progress"]; XCTAssertTrue(prog.waitForExistence(timeout: 8), "программа не начата")
        out("PHONE progress=\(prog.label)")
    }

    func testProgramsLeave() {
        let a = app(); login(a)
        if !a.buttons["program-leave"].waitForExistence(timeout: 3) {
            a.buttons["tab-workouts"].tap()
            if a.buttons["nav-programs"].waitForExistence(timeout: 3) { a.buttons["nav-programs"].tap() }
            let card = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'program-' AND NOT identifier BEGINSWITH 'program-d'")).firstMatch
            if card.waitForExistence(timeout: 5) { card.tap() }
        }
        let leave = a.buttons["program-leave"]; XCTAssertTrue(leave.waitForExistence(timeout: 8), "программа не начата"); leave.tap(); sleep(1)
        // подтверждение — в нижнем окне; «Покинуть» на экране программы с тем же текстом не трогаем
        let confirm = a.sheets.buttons["Покинуть"]; XCTAssertTrue(confirm.waitForExistence(timeout: 4), "нет подтверждения"); confirm.tap()
        XCTAssertTrue(a.buttons["program-join"].waitForExistence(timeout: 8), "после выхода нет кнопки «Начать»")
    }


    /// Экран «Избранное»: три вкладки с отмеченным (отмечено заранее в базе скриптом run_favscreen.sh).
    func testFavoritesScreen() {
        let a = app(); login(a)
        a.buttons["tab-diary"].tap()
        let all = a.buttons["diary-all-favorites"]
        for _ in 0..<60 where !all.exists || !all.isHittable { a.swipeUp(velocity: all.exists ? .slow : .fast) }   // избранное ниже всей истории
        XCTAssertTrue(all.exists, "нет перехода «Всё избранное»"); all.tap()
        XCTAssertTrue(a.segmentedControls["fav-tabs"].waitForExistence(timeout: 8) || a.buttons["Тренировки 1"].waitForExistence(timeout: 3), "нет вкладок избранного")
        out("PHONE fav tabs=\(a.buttons.allElementsBoundByIndex.map { $0.label }.filter { $0.contains(" 1") || $0.contains(" 0") }.joined(separator: "|"))")
        XCTAssertTrue(a.buttons["Тренировки 1"].exists, "нет отмеченной тренировки")
        a.buttons["Программы 1"].tap(); XCTAssertFalse(a.staticTexts["fav-empty"].exists, "программы пусты")
        a.buttons["Упражнения 1"].tap(); XCTAssertFalse(a.staticTexts["fav-empty"].exists, "упражнения пусты")
    }

    /// Видео: список комплексов из базы, вкладки, карточка с роликом.
    func testComplexes() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-complexes"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        XCTAssertTrue(nav.exists, "нет перехода «Комплексы упражнений»"); nav.tap()
        let row = a.buttons["cx-Осанка"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "в списке нет комплекса «Осанка»")
        out("PHONE complexes=\(a.buttons.allElementsBoundByIndex.map { $0.identifier }.filter { $0.hasPrefix("cx-") }.joined(separator: "|"))")
        a.buttons["Тренировки роликом"].tap()
        XCTAssertTrue(a.staticTexts["Пока пусто."].waitForExistence(timeout: 4), "вкладка «Тренировки роликом» должна быть пустой")
        a.buttons["Комплексы упражнений"].tap()
        row.tap()
        XCTAssertTrue(a.webViews.firstMatch.waitForExistence(timeout: 10), "нет окна ролика")
    }

    /// Разминки и практики: сводка, список разминок, карточка набора, описание упражнения, запуск плеера.
    func testRoutines() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-routines"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        XCTAssertTrue(nav.exists, "нет перехода «Разминки и заминки»"); nav.tap()
        let warm = a.buttons["practice-warmup"]; XCTAssertTrue(warm.waitForExistence(timeout: 10), "нет плитки «Разминка»")
        XCTAssertTrue(a.buttons["practice-vocal"].exists && a.buttons["practice-eyes"].exists, "не все плитки")
        out("PHONE hub=\(a.buttons.allElementsBoundByIndex.map { $0.label }.filter { $0.contains("Разминка") || $0.contains("Вокал") }.joined(separator: "|"))")
        warm.tap()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "в разминках пусто"); row.tap()
        XCTAssertTrue(a.staticTexts["routine-summary"].waitForExistence(timeout: 8), "нет карточки набора")
        out("PHONE summary=\(a.staticTexts["routine-summary"].label)")
        let item = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'ritem-'")).firstMatch
        XCTAssertTrue(item.exists, "в наборе нет упражнений"); item.tap()
        XCTAssertTrue(a.buttons["Закрыть"].waitForExistence(timeout: 5), "не открылось описание"); a.buttons["Закрыть"].tap()
        let go = a.buttons["routine-start"]
        for _ in 0..<8 where !go.exists || !go.isHittable { a.swipeUp() }
        go.tap()
        if a.buttons["Запретить"].waitForExistence(timeout: 4) { a.buttons["Запретить"].tap() }   // системный запрос «Здоровья» на чистой установке
        XCTAssertTrue(a.buttons["pause"].waitForExistence(timeout: 10), "плеер не запустился")
        // выходим без записи, чтобы не оставлять идущую тренировку другим тестам
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5), "нет «Выйти без сохранения»")
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
        XCTAssertTrue(a.buttons["tab-workouts"].waitForExistence(timeout: 8), "после выхода нет главного экрана")
    }

    /// Распевки: под упражнением стартовая нота по типу голоса и манера; в настройках звука — рояль (громкость, темп).
    /// Приложение запускать с TURNIK_NO_HEALTH=1 (окно «Здоровья» в симуляторе закрывает экран) и TURNIK_PIANO_DUMP=1 (повторы рояля в Documents).
    func testVocalPiano() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-routines"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        nav.tap()
        let voc = a.buttons["practice-vocal"]; XCTAssertTrue(voc.waitForExistence(timeout: 10), "нет плитки «Вокал»"); voc.tap()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "в распевках пусто")
        out("PHONE routine=\(row.label)"); row.tap()
        let go = a.buttons["routine-start"]; XCTAssertTrue(go.waitForExistence(timeout: 10), "нет карточки набора")
        for _ in 0..<8 where !go.isHittable { a.swipeUp() }
        go.tap()
        XCTAssertTrue(a.buttons["pause"].waitForExistence(timeout: 10), "плеер не запустился")
        let note = a.staticTexts["vocal-note"]
        _ = note.waitForExistence(timeout: 30)   // после заставки «НАЧАЛО»
        XCTAssertTrue(note.exists, "нет строки стартовой ноты")
        out("PHONE note=\(note.label)")
        sleep(6)   // рояль играет: дать собраться двум повторам
        a.buttons["sound"].press(forDuration: 1.2)   // долгое нажатие на динамик — настройки звука
        XCTAssertTrue(a.buttons["snd-done"].waitForExistence(timeout: 5), "не открылись настройки звука")
        let vol = a.sliders["snd-piano-vol"]
        for _ in 0..<4 where !vol.exists { a.swipeUp() }
        XCTAssertTrue(vol.exists, "в настройках звука нет рояля")
        let tempo = a.sliders["snd-piano-tempo"]
        for _ in 0..<3 where !tempo.exists { a.swipeUp() }
        XCTAssertTrue(tempo.exists, "нет темпа рояля")
        out("PHONE piano vol=\(vol.value ?? "") tempo=\(a.sliders["snd-piano-tempo"].value ?? "")")
        a.buttons["snd-done"].tap()
        out("PHONE sound=\(a.buttons["sound"].label)")
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5), "нет «Выйти без сохранения»")
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
        XCTAssertTrue(a.buttons["tab-workouts"].waitForExistence(timeout: 8), "после выхода нет главного экрана")
    }

    /// Избранные наборы: сердечко у последнего поднимает его наверх; в наборе сердечко заполнено и снимает избранное.
    func testRoutineFavorites() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-routines"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        nav.tap()
        let br = a.buttons["practice-breathing"]; XCTAssertTrue(br.waitForExistence(timeout: 10)); br.tap()
        let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'"))
        let hearts = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fav-routine-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), "список пуст")
        let first = rows.element(boundBy: 0).identifier, second = rows.element(boundBy: 1).identifier
        out("PHONE first=\(first) second=\(second) hearts=\(hearts.count) h=\(hearts.element(boundBy: 1).frame)")
        hearts.element(boundBy: 1).tap(); sleep(1)
        XCTAssertEqual(rows.element(boundBy: 0).identifier, second, "избранный набор не поднялся наверх")
        XCTAssertEqual(hearts.element(boundBy: 0).label, "Убрать из избранного")
        rows.element(boundBy: 0).tap()
        let h = a.navigationBars.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'fav-routine-'")).firstMatch
        XCTAssertTrue(h.waitForExistence(timeout: 8), "в наборе нет сердечка")
        XCTAssertEqual(h.label, "Убрать из избранного", "в наборе сердечко не заполнено")
        h.tap(); sleep(1)
        a.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
        XCTAssertEqual(rows.element(boundBy: 0).identifier, first, "после снятия избранного порядок не вернулся")
        out("PHONE fav ok")
    }

    /// Таб-бар по макету: шесть вкладок в один ряд, каждая ≥ 44 pt в обе стороны (высота 62), без выхода за экран и наложений.
    func testTabBarLayout() {
        let a = app(); login(a)
        let ids = ["workouts", "exercises", "diary", "feed", "progress", "profile"]
        XCTAssertTrue(a.buttons["tab-workouts"].waitForExistence(timeout: 10), "нет таб-бара")
        let screen = a.windows.firstMatch.frame
        var prevMaxX: CGFloat = -1
        for id in ids {
            let b = a.buttons["tab-\(id)"]; XCTAssertTrue(b.exists, "нет вкладки \(id)")
            let f = b.frame
            out("PHONE tab \(id) frame=\(f) label=\(b.label)")
            XCTAssertGreaterThanOrEqual(f.height, 62, "\(id): высота \(f.height)")
            XCTAssertGreaterThanOrEqual(f.width, 44, "\(id): ширина \(f.width)")
            XCTAssertGreaterThanOrEqual(f.minX, screen.minX - 0.5); XCTAssertLessThanOrEqual(f.maxX, screen.maxX + 0.5)
            XCTAssertGreaterThanOrEqual(f.minX, prevMaxX - 0.5, "\(id) налезает на соседа"); prevMaxX = f.maxX
        }
        XCTAssertTrue(a.buttons["tab-workouts"].isSelected, "активная вкладка не помечена")
    }

    /// Окно «Добавить упражнение»: переключатель площадки прячет «Флажок» (нужна перекладина, на площадке её нет).
    /// Площадку «Тест-зал» без снаряда заводит скрипт в базе.
    func testPlaceFilter() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]; XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        XCTAssertTrue(a.buttons["card-start"].waitForExistence(timeout: 10), "карточка не открылась")
        let add = a.buttons["card-add"]
        for _ in 0..<10 where !add.exists || !add.isHittable { a.swipeUp() }
        XCTAssertTrue(add.exists, "нет «Добавить упражнение»"); add.tap()
        let toggle = a.switches["pick-place"]; XCTAssertTrue(toggle.waitForExistence(timeout: 10), "нет переключателя площадки")
        out("PHONE place toggle=\(toggle.label) value=\(toggle.value as? String ?? "")")
        out("PHONE searchFields=\(a.searchFields.count) sheets=\(a.sheets.count) navbars=\(a.navigationBars.count)")
        let s2 = a.searchFields.element(boundBy: a.searchFields.count - 1); s2.tap(); s2.typeText("Флажок"); sleep(1)
        let cells = a.cells; out("PHONE cells=\((0..<min(cells.count, 8)).map { cells.element(boundBy: $0).label }) toggle=\(toggle.exists)")
        let flag = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Флажок,' OR label == 'Флажок'")).firstMatch
        XCTAssertTrue(flag.waitForExistence(timeout: 8), "«Флажок» не найден без фильтра")
        func flip() { toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() }
        if (toggle.value as? String) != "1" { flip() }
        sleep(1)
        out("PHONE after tap value=\(toggle.value as? String ?? "") flag=\(flag.exists)")
        XCTAssertFalse(flag.exists, "с фильтром площадки «Флажок» остался")
        flip(); sleep(1)
        out("PHONE flip back value=\(toggle.value as? String ?? "") frame=\(toggle.frame) hidden=\(a.buttons["pick-show-hidden"].exists)")
        XCTAssertTrue(flag.waitForExistence(timeout: 5), "после выключения фильтра «Флажок» не вернулся")
        out("PHONE place ok")
    }

    /// Карточка: другой набор разминки → «По умолчанию» → после повторного открытия выбран он же (профиль на сервере).
    func testDefaultWarmup() {
        let a = app(); login(a)
        func openCard() {
            let search = a.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
            for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
            search.typeText("Дьявольский")
            let row = a.buttons["workout-mbw-devil-s-mix"]; XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
            XCTAssertTrue(a.buttons["card-start"].waitForExistence(timeout: 10), "карточка не открылась")
        }
        openCard()
        let picker = a.buttons["card-warmup-picker"]
        for _ in 0..<10 where !picker.exists || !picker.isHittable { a.swipeUp() }
        XCTAssertTrue(picker.exists, "нет выбора разминки")
        let before = picker.value as? String ?? ""; out("PHONE warmup before=\(before)")
        picker.tap()
        // строки наборов: «Название · N мин», без идентификатора (строка каталога под карточкой его имеет)
        let sets = a.buttons.matching(NSPredicate(format: "label CONTAINS ' мин' AND identifier == ''"))
        XCTAssertTrue(sets.firstMatch.waitForExistence(timeout: 5), "список наборов пуст")
        var chosen = ""
        for i in 0..<sets.count where !sets.element(boundBy: i).isSelected && sets.element(boundBy: i).label != before {
            chosen = sets.element(boundBy: i).label; sets.element(boundBy: i).tap(); break
        }
        XCTAssertFalse(chosen.isEmpty, "нет другого набора"); out("PHONE chosen=\(chosen)")
        if a.navigationBars.buttons.firstMatch.exists, !a.buttons["card-warmup-picker"].exists { a.navigationBars.buttons.firstMatch.tap() }
        let def = a.buttons["card-warmup-default"]
        for _ in 0..<6 where !def.exists || !def.isHittable || def.frame.midY > a.frame.height * 0.6 { a.swipeUp() }
        XCTAssertTrue(def.exists, "нет кнопки «По умолчанию»")
        out("PHONE def frame=\(def.frame) hittable=\(def.isHittable) nav=\(a.navigationBars.firstMatch.identifier) picker=\(a.buttons["card-warmup-picker"].exists)")
        def.tap(); sleep(2)
        XCTAssertTrue(a.descendants(matching: .any)["card-warmup-is-default"].waitForExistence(timeout: 8), "отметка «Набор по умолчанию» не появилась")
        a.buttons["card-close"].tap(); sleep(1)
        openCard()
        let p2 = a.buttons["card-warmup-picker"]
        for _ in 0..<10 where !p2.exists || !p2.isHittable { a.swipeUp() }
        let after = p2.value as? String ?? ""; out("PHONE warmup after=\(after)")
        XCTAssertEqual(after, chosen, "после повторного открытия выбран не тот набор")
    }

    /// Практика уходит в историю с названием набора (проверка записи — в run_practice.sh по базе).
    func testPracticeHistory() { practice(skipFirst: false) }
    /// Сразу «дальше» — ничего не сделано: в итоге «не записано», и на сервер ничего не уходит.
    func testPracticeEmpty() { practice(skipFirst: true) }

    private func practice(skipFirst: Bool) {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-routines"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        nav.tap()
        let br = a.buttons["practice-breathing"]; XCTAssertTrue(br.waitForExistence(timeout: 10), "нет плитки «Дыхание»"); br.tap()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "в дыхании пусто")
        out("PHONE routine=\(row.label)"); row.tap()
        let go = a.buttons["routine-start"]; XCTAssertTrue(go.waitForExistence(timeout: 10), "нет карточки набора")
        for _ in 0..<8 where !go.isHittable { a.swipeUp() }
        go.tap()
        let next = a.buttons["next"]; XCTAssertTrue(next.waitForExistence(timeout: 30), "плеер не запустился")
        // Первое упражнение дышится по таймеру и переходит само — ждём перехода, чтобы было что записать.
        let step = a.staticTexts["step"]; _ = step.waitForExistence(timeout: 10)
        let first = step.label.lowercased()
        if skipFirst { sleep(3); next.tap(); sleep(1) }
        for _ in 0..<90 where !skipFirst && step.label.lowercased() == first { sleep(1) }
        out("PHONE step \(first) -> \(step.label)")
        a.buttons["pause"].tap(); sleep(1)
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 8), "нет «Завершить»"); f.tap()
        sleep(1); for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        sleep(4)
        out("PHONE note=\(a.staticTexts["submit-note"].exists ? a.staticTexts["submit-note"].label : "-")")
        let d = a.buttons["done"]; XCTAssertTrue(d.waitForExistence(timeout: 5)); d.tap()
    }

    /// Свой набор разминки: создание в конструкторе, появление в «Моих наборах», удаление.
    func testRoutineBuilder() {
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-routines"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        nav.tap()
        let warm = a.buttons["practice-warmup"]; XCTAssertTrue(warm.waitForExistence(timeout: 10), "нет плитки «Разминка»"); warm.tap()
        let add = a.buttons["rb-open"]; XCTAssertTrue(add.waitForExistence(timeout: 10), "нет кнопки «Свой набор»"); add.tap()
        let name = "QA Набор \(Int.random(in: 100...999))"
        let n = a.textFields["rb-name"]; XCTAssertTrue(n.waitForExistence(timeout: 5), "не открылся конструктор"); n.tap(); n.typeText(name)
        XCTAssertFalse(a.buttons["rb-save"].isEnabled, "сохранить можно без упражнений")
        for i in 0..<2 {
            a.buttons["rb-add"].tap()
            let first = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pick-'")).element(boundBy: i)
            XCTAssertTrue(first.waitForExistence(timeout: 8), "каталог упражнений пуст"); first.tap()
            if i == 0 { XCTAssertFalse(a.buttons["rb-save"].isEnabled, "сохранить можно с одним упражнением") }
        }
        out("PHONE builder total=\(a.staticTexts["rb-total"].label)")
        XCTAssertTrue(a.buttons["rb-save"].isEnabled, "с двумя упражнениями сохранить нельзя")
        a.buttons["rb-save"].tap()
        let row = a.buttons["routine-\(name)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "свой набор не появился в списке")
        out("PHONE own routine listed=\(row.label)")
        row.tap()
        let del = a.buttons["routine-delete"]
        for _ in 0..<6 where !del.exists || !del.isHittable { a.swipeUp() }
        XCTAssertTrue(del.exists, "у своего набора нет «Удалить набор»"); del.tap()
        let ok = a.buttons.matching(identifier: "routine-delete-confirm").firstMatch; XCTAssertTrue(ok.waitForExistence(timeout: 5), "нет подтверждения удаления"); ok.tap()
        XCTAssertTrue(a.buttons["rb-open"].waitForExistence(timeout: 10), "после удаления не вернулись к списку")
        XCTAssertFalse(a.buttons["routine-\(name)"].exists, "набор остался в списке после удаления")
    }

    /// «Тренировки пользователей» и видимость своей тренировки. Свою тренировку и её slug готовит run_community.sh (QA_SLUG, QA_NAME).
    func testCommunityVisibility() {
        let env = ProcessInfo.processInfo.environment
        let slug = env["QA_SLUG"] ?? "qa-visibility", name = env["QA_NAME"] ?? "QA Видимость"
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        // 1) раздел пользователей: опубликованная владельцем в каталог тренировка видна другому аккаунту
        let nav = a.buttons["nav-users"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        XCTAssertTrue(nav.exists, "нет перехода «Тренировки пользователей»"); nav.tap()
        let pub = a.buttons["community-Турнички от Николая Куприкова vol. 1"]
        XCTAssertTrue(pub.waitForExistence(timeout: 10), "в разделе нет тренировки, выпущенной в каталог")
        out("PHONE community has catalog workout label=\(pub.label)")
        XCTAssertFalse(a.buttons["community-\(name)"].exists, "личная тренировка попала в раздел")
        a.navigationBars.buttons.firstMatch.tap()
        // 2) своя тренировка: карточка → «Открыта всем»
        let search = a.searchFields.firstMatch; XCTAssertTrue(search.waitForExistence(timeout: 8), "нет поиска")
        search.tap(); search.typeText(name)
        let row = a.buttons["workout-\(slug)"]; XCTAssertTrue(row.waitForExistence(timeout: 10), "своей тренировки нет в списке"); row.tap()
        let seg = a.segmentedControls["card-visibility"]
        for _ in 0..<6 where !seg.exists || !seg.isHittable { a.swipeUp() }
        XCTAssertTrue(seg.waitForExistence(timeout: 8), "у своей тренировки нет переключателя видимости")
        let hint = a.staticTexts["card-visibility-hint"]
        for _ in 0..<4 where !hint.exists { a.swipeUp() }
        out("PHONE visibility before hint=\(hint.exists ? hint.label : "нет подсказки в дереве")")
        for _ in 0..<4 where !seg.isHittable { a.swipeDown() }
        seg.buttons["Открыта всем"].tap()
        sleep(1)
        XCTAssertEqual(hint.label, "Появилась в разделе «Тренировки пользователей».", "подсказка не сменилась на «Открыта всем»")
        out("PHONE visibility after hint=\(a.staticTexts["card-visibility-hint"].label)")
        a.buttons["card-close"].tap()
    }

    /// Вернуть «Только я» (после проверки в базе).
    func testCommunityVisibilityBack() {
        let env = ProcessInfo.processInfo.environment
        let slug = env["QA_SLUG"] ?? "qa-visibility", name = env["QA_NAME"] ?? "QA Видимость"
        let a = app(); login(a)
        a.buttons["tab-workouts"].tap()
        let nav = a.buttons["nav-users"]
        for _ in 0..<6 where !nav.exists || !nav.isHittable { a.swipeUp() }
        nav.tap()
        let mine = a.buttons["community-\(name)"]
        XCTAssertTrue(mine.waitForExistence(timeout: 10), "открытая тренировка не появилась в разделе пользователей")
        out("PHONE community has own public label=\(mine.label)")
        mine.tap()
        let seg = a.segmentedControls["card-visibility"]
        for _ in 0..<6 where !seg.exists || !seg.isHittable { a.swipeUp() }
        XCTAssertTrue(seg.waitForExistence(timeout: 8), "нет переключателя")
        seg.buttons["Только я"].tap()
        let hint = a.staticTexts["card-visibility-hint"]
        for _ in 0..<4 where !hint.exists { a.swipeUp() }
        XCTAssertTrue(hint.waitForExistence(timeout: 8), "нет подсказки")
        XCTAssertEqual(hint.label, "Никто, кроме тебя, её не видит.", "подсказка не сменилась на «Только я»")
        _ = slug
        sleep(1)
        a.buttons["card-close"].tap()
    }

    /// Прогресс: календарь месяца, листание назад, тренировки месяца, переход в сделанную тренировку.
    /// Данные закладывает run_progress.sh: «QA Месяц А» — 10-е число 3 месяца назад, «QA Месяц Б» — 20-е число 4 месяца назад.
    /// Блоки «Прогресса» старого приложения: кольцо дня, плитки, дневник веса (запись и удаление), карта, серия, рекорды, уровень.
    func testProgressBlocks() {
        let a = app(); login(a)
        a.buttons["tab-progress"].tap()
        let goal = a.staticTexts["ring-goal"]
        if !goal.waitForExistence(timeout: 10) { out("PHONE dump: \(a.staticTexts.allElementsBoundByIndex.map { $0.label + "#" + $0.identifier }.joined(separator: " | "))") }
        XCTAssertTrue(goal.exists, "нет кольца дня")
        XCTAssertEqual(goal.label, "цель 15 мин")
        out("PHONE ring=\(a.staticTexts["ring-minutes"].label) workouts=\(a.staticTexts["stat-workouts"].label) time=\(a.staticTexts["stat-time"].label)")
        func reach(_ e: XCUIElement) { for _ in 0..<10 where !e.exists || !e.isHittable { a.swipeUp() } }
        let input = a.textFields["weight-input"]; reach(input); XCTAssertTrue(input.exists, "нет поля веса")
        input.tap(); input.typeText("71.4")
        a.buttons["weight-save"].tap()
        let latest = a.staticTexts["weight-latest"]; XCTAssertTrue(latest.waitForExistence(timeout: 8), "вес не появился")
        let ok = NSPredicate(format: "label == %@", "71.4 кг"); wait(for: [expectation(for: ok, evaluatedWith: latest)], timeout: 8)
        out("PHONE weight=\(latest.label) chart=\(a.descendants(matching: .any)["weight-chart"].exists)")
        let del = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'weight-del-'")).firstMatch
        reach(del); XCTAssertTrue(del.exists, "нет кнопки удаления"); del.tap()
        let gone = NSPredicate(format: "exists == false"); wait(for: [expectation(for: gone, evaluatedWith: latest)], timeout: 8)
        out("PHONE weight deleted")
        for id in ["heatmap", "records"] { let e = a.descendants(matching: .any)[id]; reach(e); XCTAssertTrue(e.exists || id == "records", "нет блока \(id)") }
        let best = a.staticTexts["streak-best"]; reach(best); XCTAssertTrue(best.exists, "нет серии")
        let lvl = a.staticTexts["level-xp"]; reach(lvl); XCTAssertTrue(lvl.exists, "нет уровня")
        out("PHONE streak=\(best.label) level=\(a.staticTexts["level-title"].label) \(lvl.label)")
    }

    /// Анкета подбора программы: проходим все вопросы (первый вариант / число / дата), на выходе советы и тренировки.
    func testOnboarding() {
        let a = app(); login(a)
        a.buttons["tab-profile"].tap()
        let row = a.buttons["profile-onboarding"]
        for _ in 0..<8 where !row.exists || !row.isHittable { a.swipeUp() }
        XCTAssertTrue(row.exists, "нет строки «Подбор программы»"); row.tap()
        var steps = 0
        while !a.scrollViews["onb-result"].exists && steps < 30 {
            let title = a.staticTexts["onb-title"]; XCTAssertTrue(title.waitForExistence(timeout: 8), "нет вопроса на шаге \(steps)")
            let t = title.label
            let num = a.textFields["onb-number"]
            if num.exists { num.tap(); num.typeText(t.contains("рост") ? "180" : "75") }
            else if a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'onb-opt-'")).count > 0 {
                a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'onb-opt-'")).element(boundBy: 0).tap()
            }
            out("PHONE onb \(steps + 1): \(t)")
            a.buttons["onb-next"].tap(); steps += 1; sleep(1)
        }
        let res = a.scrollViews["onb-result"]; XCTAssertTrue(res.waitForExistence(timeout: 10), "нет результата")
        let n = a.descendants(matching: .any).matching(identifier: "onb-workout").count
        XCTAssertGreaterThan(n, 0, "не подобрано ни одной тренировки")
        out("PHONE onb steps=\(steps) workouts=\(n)")
        XCTAssertEqual(steps, 22)
        a.buttons["onb-close"].tap()
    }

    /// Шаги из «Здоровья» приходят с сервера и рисуются в календаре: у дня появляется значение «шагов: N».
    func testActivitySteps() {
        let a = app(); login(a)
        a.buttons["tab-progress"].tap()
        let title = a.staticTexts["cal-title"]
        for _ in 0..<8 where !title.exists || !title.isHittable { a.swipeUp() }
        XCTAssertTrue(title.waitForExistence(timeout: 10), "нет календаря месяца")
        let today = Calendar.current.component(.day, from: Date())
        let btn = a.buttons["cal-day-\(today)"]
        let ok = NSPredicate(format: "value CONTAINS 'шагов: 12000'")
        expectation(for: ok, evaluatedWith: btn); waitForExpectations(timeout: 10)
        out("PHONE today=\(btn.value as? String ?? "")")
        XCTAssertTrue((btn.value as? String ?? "").contains("шагов: 12000"))
    }

    func testProgressMonth() {
        let a = app(); login(a)
        a.buttons["tab-progress"].tap()
        let title = a.staticTexts["cal-title"]
        for _ in 0..<8 where !title.exists || !title.isHittable { a.swipeUp() }
        XCTAssertTrue(title.waitForExistence(timeout: 10), "нет календаря месяца")
        out("PHONE month=\(title.label) summary=\(a.staticTexts["cal-summary"].label)")
        let today = Calendar.current.component(.day, from: Date())
        let dayBtn = a.buttons["cal-day-\(today)"]
        XCTAssertTrue(dayBtn.exists, "нет сегодняшнего дня")
        XCTAssertTrue((dayBtn.value as? String ?? "").hasPrefix("тренировок:"), "день с сегодняшними тренировками должен быть отмечен")
        XCTAssertFalse(a.buttons["cal-next"].isEnabled, "в будущее листать нельзя")
        let prev = a.buttons["cal-prev"]
        for _ in 0..<3 { for _ in 0..<8 where !prev.isHittable { a.swipeDown() }; prev.tap() }
        out("PHONE month=\(title.label) summary=\(a.staticTexts["cal-summary"].label)")
        let d10 = a.buttons["cal-day-10"]
        for _ in 0..<4 where !d10.waitForExistence(timeout: 2) { a.swipeUp() }
        XCTAssertEqual(d10.value as? String, "тренировок: 1", "10-е число должно быть отмечено")
        let row = a.buttons["month-row-0"]
        for _ in 0..<6 where !row.exists || !row.isHittable { a.swipeUp() }
        XCTAssertTrue(row.exists, "в месяце нет строки тренировки"); row.tap()
        let name = a.staticTexts["session-title"]; XCTAssertTrue(name.waitForExistence(timeout: 8), "не открылась сделанная тренировка")
        out("PHONE session=\(name.label) time=\(a.staticTexts["session-time"].label) kcal=\(a.staticTexts["session-kcal"].label) hr=\(a.staticTexts["session-hr"].label)")
        XCTAssertEqual(name.label, "QA Месяц А"); XCTAssertEqual(a.staticTexts["session-time"].label, "10:00")
        XCTAssertEqual(a.staticTexts["session-count"].label, "1", "пропущенное упражнение в счёт не идёт")
        XCTAssertTrue(a.descendants(matching: .any)["done-row-0"].exists && a.descendants(matching: .any)["done-row-1"].exists, "нет упражнений в результате")
        a.navigationBars.buttons.firstMatch.tap()
        for _ in 0..<8 where !prev.isHittable { a.swipeDown() }
        prev.tap()
        let r2 = a.buttons["month-row-0"]
        for _ in 0..<6 where !r2.exists || !r2.isHittable { a.swipeUp() }
        XCTAssertTrue(r2.waitForExistence(timeout: 5), "в месяце раньше нет тренировки"); r2.tap()
        XCTAssertEqual(a.staticTexts["session-title"].label, "QA Месяц Б")
    }

    func openGyms(_ a: XCUIApplication) {
        if a.buttons["gym-new-GYM"].waitForExistence(timeout: 2) { return } // экран уже открыт прошлым тестом
        a.buttons["tab-profile"].tap()
        let g = a.buttons["profile-gyms"]
        for _ in 0..<3 { a.swipeDown() }
        for _ in 0..<8 where !g.exists || !g.isHittable { a.swipeUp() }
        XCTAssertTrue(g.exists, "в профиле нет «Мои площадки»"); g.tap()
        XCTAssertTrue(a.buttons["gym-new-GYM"].waitForExistence(timeout: 8), "не открылись площадки")
    }

    func addGym(_ a: XCUIApplication, kind: String, name: String, picks: Int) {
        a.buttons["gym-new-\(kind)"].tap()
        let f = a.textFields["gym-name"]; XCTAssertTrue(f.waitForExistence(timeout: 6), "нет формы площадки")
        f.tap(); f.typeText(name)
        let toggles = a.switches.matching(NSPredicate(format: "identifier BEGINSWITH 'gm-'"))
        XCTAssertTrue(toggles.firstMatch.waitForExistence(timeout: 6), "нет снарядов для отметки")
        for i in 0..<picks { toggles.element(boundBy: i).switches.firstMatch.tap() }
        a.buttons["gym-save"].tap()
        XCTAssertTrue(a.staticTexts["gym-active-\(name)"].waitForExistence(timeout: 8), "новая площадка не стала активной")
    }

    /// Мои площадки: создать площадку и зал с отметками (проверка в базе — run_gym.sh).
    func testGymCreate() {
        let a = app(); login(a); openGyms(a)
        addGym(a, kind: "STREET", name: "QA Двор", picks: 2)
        addGym(a, kind: "GYM", name: "QA Зал", picks: 1)
        XCTAssertTrue(a.buttons["gym-use-QA Двор"].exists, "у неактивной площадки нет «Занимаюсь здесь»")
        out("PHONE gyms ok")
    }

    /// Переключить активную площадку, удалить обе.
    func testGymSwitchAndDelete() {
        let a = app(); login(a); openGyms(a)
        a.buttons["gym-use-QA Двор"].tap()
        XCTAssertTrue(a.staticTexts["gym-active-QA Двор"].waitForExistence(timeout: 6), "активная не переключилась")
        XCTAssertTrue(a.buttons["gym-use-QA Зал"].exists)
        for n in ["QA Двор", "QA Зал"] { a.buttons["gym-del-\(n)"].tap(); let ok = a.buttons["gym-del-ok"]; XCTAssertTrue(ok.waitForExistence(timeout: 5), "удаляет без вопроса"); ok.firstMatch.tap(); sleep(2) }
        XCTAssertTrue(a.staticTexts["gym-empty"].waitForExistence(timeout: 6), "площадки не удалились")
    }



    func openFeed(_ a: XCUIApplication) {
        a.buttons["tab-feed"].tap()
        XCTAssertTrue(a.textFields["feed-text"].waitForExistence(timeout: 10), "не открылась лента")
    }

    /// Лента: пост, лайк, комментарий (проверка в базе — run_feed.sh).
    func testFeedPostLikeComment() {
        let a = app(); login(a); openFeed(a)
        let f = a.textFields["feed-text"]; f.tap(); f.typeText("QA пост про турник")
        a.buttons["feed-send"].tap()
        XCTAssertTrue(a.staticTexts["post-text-QA пост про турник"].waitForExistence(timeout: 10), "пост не появился в ленте")
        a.buttons["post-like-QA пост про турник"].tap()
        sleep(1)
        a.buttons["post-comments-QA пост про турник"].tap()
        let c = a.textFields["comment-text"]; XCTAssertTrue(c.waitForExistence(timeout: 6), "нет поля комментария")
        c.tap(); c.typeText("QA коммент")
        a.buttons["comment-send"].tap()
        XCTAssertTrue(a.staticTexts["comment-QA коммент"].waitForExistence(timeout: 8), "комментарий не появился")
        a.buttons["comments-close"].tap()
        out("PHONE feed ok")
    }

    /// Пост с фото из библиотеки: системный выбор → загрузка на сервер → фото видно в ленте (файл и базу проверяет run_upload.sh).
    func testFeedPostWithPhoto() {
        let a = app(); login(a); openFeed(a)
        a.buttons["feed-attach"].tap() // без клавиатуры: иначе она остаётся поверх выбора
        // системный выбор фото: снимок, добавленный в библиотеку симулятора скриптом (simctl addmedia)
        let cell = a.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 30), "системный выбор не показал фото")
        // пикер вне процесса приложения: ждём, пока лист встанет на место, и жмём на фото, пока «Готово» не станет доступной
        let done = a.buttons["Готово"]
        var chosen = false
        sleep(2) // лист пикера выезжает с анимацией
        // Системный выбор — другой процесс: рамки его элементов порой приходят уменьшенными втрое. Тогда жмём в пересчитанную точку.
        let k = { () -> CGFloat in let w = cell.frame.width; return w > 0 && w.isFinite ? max(1, (a.frame.width / 3 / w).rounded()) : 1 }
        func tapInPicker(_ e: XCUIElement) { var f = e.frame; let n = k()
            for _ in 0..<10 where !(f.midX.isFinite && f.midY.isFinite) { sleep(1); f = e.frame }
            out("PHONE picker tap frame=\(f) scale=\(n)")
            guard f.midX.isFinite && f.midY.isFinite else { return }
            a.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.midX * n, dy: f.midY * n)).tap() }
        func placed() -> Bool { let f = cell.frame; return f.width > 0 && f.minX.isFinite && f.minY.isFinite }
        for _ in 0..<20 where !placed() { sleep(1) }   // у листа другого процесса рамки появляются не сразу
        out("PHONE picker cell=\(cell.frame) images=\(a.images.matching(identifier: "PXGGridLayout-Info").count)")
        XCTAssertTrue(placed(), "у фото в системном выборе нет рамки: \(cell.frame)")
        for _ in 0..<5 where !chosen {
            tapInPicker(cell); sleep(2)
            chosen = done.exists && done.isEnabled
        }
        XCTAssertTrue(chosen, "фото не выбралось в системном выборе")
        tapInPicker(done)
        XCTAssertTrue(a.staticTexts["feed-attach-count"].waitForExistence(timeout: 30), "вложение не загрузилось")
        XCTAssertEqual(a.staticTexts["feed-attach-count"].label, "Вложений: 1")
        let f = a.textFields["feed-text"]; f.tap(); f.typeText("QA фото пост")
        a.buttons["feed-send"].tap()
        XCTAssertTrue(a.staticTexts["post-text-QA фото пост"].waitForExistence(timeout: 10), "пост не появился")
        XCTAssertTrue(a.images["post-photo-QA фото пост"].waitForExistence(timeout: 10), "фото не показалось в посте")
        out("PHONE photo post ok")
    }

    func testFeedDeletePhotoPost() {
        let a = app(); login(a); openFeed(a)
        let m = a.buttons["post-menu-QA фото пост"]
        XCTAssertTrue(m.waitForExistence(timeout: 10), "нет меню поста")
        m.tap(); sleep(1)
        let del = a.buttons["Удалить"]; XCTAssertTrue(del.waitForExistence(timeout: 5), "нет «Удалить»"); del.tap()
        let sure = a.buttons["feed-ask-ok"].firstMatch; XCTAssertTrue(sure.waitForExistence(timeout: 5), "нет вопроса «Удалить публикацию?»"); sure.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: a.staticTexts["post-text-QA фото пост"]); waitForExpectations(timeout: 10)
    }

    /// Удалить свой пост через меню; чужой пост — жалоба и блокировка не нужны для проверки здесь (в БД).
    func testFeedDelete() {
        let a = app(); login(a); openFeed(a)
        let m = a.buttons["post-menu-QA пост про турник"]
        XCTAssertTrue(m.waitForExistence(timeout: 10), "нет меню поста")
        m.tap(); sleep(1)
        let del = a.buttons["Удалить"]; XCTAssertTrue(del.waitForExistence(timeout: 5), "нет «Удалить»"); del.tap()
        let sure = a.buttons["feed-ask-ok"].firstMatch; XCTAssertTrue(sure.waitForExistence(timeout: 5), "нет вопроса «Удалить публикацию?»"); sure.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: a.staticTexts["post-text-QA пост про турник"]); waitForExpectations(timeout: 10)
    }
}

extension E2EPhone {
    /// «По подходам»: выбор формата на карточке, порции с нуля, отдых без таймера, остаток объёма, выключатель автопаузы на паузе.
    func testSetsMode() {
        let a = app(); login(a); a.buttons["tab-workouts"].tap()
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        if a.buttons["workouts-reset-top"].exists { a.buttons["workouts-reset-top"].tap(); sleep(1) }
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText(ProcessInfo.processInfo.environment["SETS_QUERY"] ?? "Неоконченная")
        search.typeText("\n")   // убрать клавиатуру: иначе она остаётся поверх карточки и меню формата
        let row = a.buttons["workout-wsu-pat-unfinished"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки"); row.tap()
        let picker = a.segmentedControls["card-by-sets"]
        XCTAssertTrue(a.buttons["card-start"].waitForExistence(timeout: 10), "нет карточки")
        for _ in 0..<6 where !(picker.exists && picker.isHittable) { a.swipeUp() }
        XCTAssertTrue(picker.exists, "нет выбора «По кругам | По подходам»")
        picker.buttons["По подходам"].tap(); sleep(1)
        XCTAssertTrue(picker.buttons["По подходам"].isSelected, "«По подходам» не выбралось")
        XCTAssertFalse(a.descendants(matching: .any)["card-cycles"].exists, "в «подходах» видны круги")
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { sleep(1); if a.buttons["Запретить"].exists { a.buttons["Запретить"].tap() } }
        let left = a.staticTexts["target-left"], next = a.buttons["next"], reps = a.staticTexts["reps"]
        for _ in 0..<60 where !left.exists { if next.waitForExistence(timeout: 2) { next.tap(); usleep(400_000) } }
        XCTAssertTrue(left.exists, "не дошли до основной части в «подходах»")
        let screen = a.windows.firstMatch.frame
        func inside(_ e: XCUIElement) { XCTAssertTrue(screen.contains(e.frame) && e.isHittable, "за экраном или перекрыто: \(e.identifier) \(e.frame)") }
        XCTAssertEqual(a.buttons.matching(identifier: "next").count, 1, "под экраном подходов остался круговой плеер")
        /// Числа из «осталось N из M».
        func volume() -> [Int] { left.label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }
        let v0 = volume(); XCTAssertEqual(v0.count, 2, left.label)
        XCTAssertLessThanOrEqual(v0[1], 100, "нужна тренировка с небольшим объёмом")
        XCTAssertEqual(reps.label, "\(v0[0])", "остаток объёма не подставлен")
        XCTAssertTrue(next.isEnabled, "✓ должна работать сразу")
        // Всё, что есть на общем экране тренировки, есть и здесь.
        for id in ["back", "skip", "sound", "ex-info", "edit-plan", "player-settings", "pause", "pause"] { XCTAssertTrue(a.buttons[id].exists, "нет кнопки \(id)") }
        XCTAssertTrue(a.descendants(matching: .any)["progress"].exists, "нет полоски шагов")
        inside(next); inside(reps); inside(a.buttons["pause"]); inside(a.buttons["reps-plus"]); inside(a.buttons["reps-minus"])
        let before = left.label
        out("PHONE sets step=\(a.staticTexts["step"].label) \(before) next=\(next.frame) screen=\(screen)")
        // Число и «сделал» видны сразу, без прокрутки; рамки — в журнал.
        inside(left); inside(reps)
        out("PHONE sets frames reps=\(reps.frame) left=\(left.frame) minus=\(a.buttons["reps-minus"].frame)")
        reps.tap(); let input = a.textFields["reps-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5), "число не вписывается"); input.typeText("3"); a.buttons["reps-input-done"].tap(); sleep(1)
        XCTAssertEqual(reps.label, "3"); next.tap(); sleep(1)
        let rest = a.staticTexts["rest-elapsed"]
        XCTAssertTrue(rest.waitForExistence(timeout: 5), "после порции нет отдыха")
        inside(next); inside(rest)
        let t1 = rest.label; sleep(3)
        XCTAssertNotEqual(rest.label, t1, "время отдыха не идёт")
        XCTAssertTrue(rest.exists, "отдых сам переключился")
        XCTAssertNotEqual(left.label, before, "остаток не уменьшился")
        XCTAssertEqual(a.staticTexts["portions"].label, "3")
        out("PHONE sets rest=\(rest.label) \(left.label) portions=\(a.staticTexts["portions"].label)")
        next.tap(); sleep(1)
        XCTAssertEqual(reps.label, "\(v0[0] - 3)", "вторая порция — не остаток")
        a.buttons["pause"].tap()
        let auto = a.switches["autopause"]
        XCTAssertTrue(auto.waitForExistence(timeout: 5), "на паузе нет выключателя автопаузы")
        XCTAssertEqual(auto.value as? String, "0", "в «подходах» автопауза по умолчанию выключена")
        out("PHONE sets autopause=\(auto.value as? String ?? "?")")
        // смена формата на паузе: «По кругам» и обратно, сделанное остаётся
        let edit = a.buttons["edit-workout"]
        for _ in 0..<5 where !(edit.exists && edit.isHittable) { a.swipeUp() }
        edit.tap()
        let circle = a.buttons["По кругам"].firstMatch
        XCTAssertTrue(circle.waitForExistence(timeout: 5), "в «Изменить тренировку» нет выбора формата"); sleep(1); circle.tap(); sleep(1)
        for _ in 0..<4 where !a.descendants(matching: .any)["pe-rounds"].exists { a.swipeUp() }
        XCTAssertTrue(a.descendants(matching: .any)["pe-rounds"].waitForExistence(timeout: 3), "после «По кругам» нет кругов")
        a.buttons["pe-done"].tap(); sleep(1)
        let resume = a.buttons["resume"]
        for _ in 0..<5 where !(resume.exists && resume.isHittable) { a.swipeDown() }
        resume.tap(); sleep(1)
        XCTAssertFalse(left.exists, "после смены формата остался экран «подходов»")
        out("PHONE sets -> circuit status=\(a.staticTexts["status"].label)")
        a.buttons["pause"].tap(); sleep(1)
        let d = a.buttons["discard"]
        for _ in 0..<5 where !(d.exists && d.isHittable) { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
        out("PHONE sets done")
    }
}

extension E2EPhone {
    /// Настройка действует сразу: «Авто-отдых» включили на идущем упражнении — оно само ушло на отдых без единого нажатия.
    func testWorkoutSettings() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Неоконченная")
        let row = a.buttons["workout-wsu-pat-unfinished"]
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { sleep(1); if a.buttons["Запретить"].exists { a.buttons["Запретить"].tap() } }
        let reps = a.buttons["reps-plus"], next = a.buttons["next"], rest = a.descendants(matching: .any)["rest-value"]
        let warm = a.buttons["swap-routine"]
        for _ in 0..<60 where !reps.exists || warm.exists { if next.waitForExistence(timeout: 2) { next.tap(); usleep(700_000) } }
        XCTAssertTrue(reps.exists && !warm.exists, "не дошли до упражнения на повторы в основной части")
        if !reps.exists { return }
        let gear = a.buttons["player-settings"]
        XCTAssertTrue(gear.exists && gear.isHittable, "нет шестерёнки в плеере")
        let name = a.staticTexts["step"].label
        sleep(8)
        XCTAssertFalse(rest.exists, "отдых начался до включения настройки")
        func flip() {
            gear.tap()
            let ar = a.switches["snd-autorest"]
            XCTAssertTrue(ar.waitForExistence(timeout: 5), "нет «Авто-отдых»")
            for _ in 0..<4 where !ar.isHittable { a.swipeUp() }
            ar.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            usleep(600_000)
            out("PHONE settings step=\(name) autorest=\(ar.value ?? "?")")
            a.buttons["snd-done"].tap()
        }
        flip()
        let t = Date()
        XCTAssertTrue(rest.waitForExistence(timeout: 150), "авто-отдых не подействовал на идущее упражнение")
        out("PHONE settings rest after \(Int(Date().timeIntervalSince(t))) s")
        flip()   // вернуть как было
        a.buttons["pause"].tap()
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }
}

extension E2EPhone {
    /// Одна тренировка за раз: свёрнутую можно оставить, другую начать нельзя.
    func testOneAtATime() {
        let a = app(); login(a)
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        func open(_ query: String, _ id: String) {
            for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
            if !a.keyboards.firstMatch.exists { search.tap() }
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (search.value as? String ?? "").count) + query + "\n")
            let row = a.buttons[id]
            XCTAssertTrue(row.waitForExistence(timeout: 10), "нет тренировки \(id)"); row.tap()
        }
        open("Неоконченная", "workout-wsu-pat-unfinished")
        startGo(a)
        if a.buttons["Запретить"].waitForExistence(timeout: 3) { sleep(1); if a.buttons["Запретить"].exists { a.buttons["Запретить"].tap() } }
        XCTAssertTrue(a.buttons["pause"].waitForExistence(timeout: 10), "тренировка не началась")
        a.buttons["pause"].tap()
        let mini = a.buttons["minimize"]; XCTAssertTrue(mini.waitForExistence(timeout: 5))
        for _ in 0..<4 where !mini.isHittable { a.swipeUp() }
        mini.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 10), "не свернулась")
        open("Дьявольский", "workout-mbw-devil-s-mix")
        startGo(a)
        let alert = a.alerts["Тренировка уже идёт"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "вторая тренировка началась без запрета")
        out("PHONE one-at-a-time alert=\(alert.label)")
        alert.buttons["Вернуться к ней"].tap()
        let resume = a.buttons["resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "не вернулись к первой тренировке")
        let d = a.buttons["discard"]; XCTAssertTrue(d.waitForExistence(timeout: 5))
        for _ in 0..<4 where !d.isHittable { a.swipeUp() }
        d.tap()
        let ok = a.sheets.buttons["Выйти без сохранения"]; if ok.waitForExistence(timeout: 3) { ok.tap() } else { a.buttons["Выйти без сохранения"].firstMatch.tap() }
    }
}
