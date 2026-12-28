import XCTest

/// Разделы часов снимаются по одному: отладочная сборка принимает `-section N` (0 Тренировки, 1 Упражнения,
/// 2 Дневник, 3 Лента, 4 Прогресс, 5 Профиль). Нужен вход (токен с телефона) и сервер на 18080.
@MainActor
final class WatchSections: XCTestCase {
    private func out(_ t: String) { print(t); try? (t + "\n").write(toFile: "/tmp/sim_watch_sections.txt", atomically: true, encoding: .utf8) }

    private func launch(_ section: Int) -> XCUIApplication {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
        a.launchArguments = ["-section", "\(section)"]
        a.launch(); sleep(4)
        return a
    }

    private func dump(_ a: XCUIApplication, _ tag: String) {
        print("=== \(tag) ===")
        for e in a.descendants(matching: .any).allElementsBoundByIndex.prefix(45) where !e.label.isEmpty {
            print("\(e.elementType.rawValue): '\(e.label.prefix(80))' id='\(e.identifier.prefix(40))'")
        }
    }

    /// Каталог: строки «36 мин · 7 упр.», сердечко избранного, метка «МОЯ».
    func testLibraryRows() {
        let a = launch(0)
        let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'"))
        for _ in 0..<12 where rows.count == 0 { XCUIDevice.shared.rotateDigitalCrown(delta: 0.6); sleep(1) }
        dump(a, "LIBRARY")
        out("WATCH rows=\(rows.count) first='\(rows.count > 0 ? rows.element(boundBy: 0).label : "-")'")
        XCTAssertGreaterThan(rows.count, 0, "нет строк тренировок")
    }

    /// Что на экране часов прямо сейчас, без проверок — для отладки входа.
    func testDump() {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
        a.activate(); sleep(2)
        dump(a, "NOW")
    }

    /// Карточка: формат, минуты, упражнения, описание, сердечко, «Старт».
    func testCard() {
        let a = launch(0)
        let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'"))
        for _ in 0..<12 where rows.count == 0 { XCUIDevice.shared.rotateDigitalCrown(delta: 0.6); sleep(1) }
        XCTAssertGreaterThan(rows.count, 0, "нет строк тренировок")
        rows.element(boundBy: 0).tap(); sleep(3)
        dump(a, "CARD")
        a.swipeUp(); sleep(1); a.swipeUp(); sleep(1)   // сердечко и переключатели — на третьей странице карточки
        let fav = a.buttons["watch-fav"]
        for _ in 0..<4 where !(fav.exists && fav.isHittable) { a.coordinate(withNormalizedOffset: .init(dx: 0.04, dy: 0.7)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.04, dy: 0.45))); sleep(1) }
        XCTAssertTrue(fav.waitForExistence(timeout: 10), "нет сердечка на карточке")
        out("WATCH card fav before=\(fav.label)")
        fav.tap(); sleep(2)
        out("WATCH card fav after=\(a.buttons["watch-fav"].label)")
        for _ in 0..<6 where !a.buttons["watch-start"].exists { a.swipeDown(); sleep(1) }
        XCTAssertTrue(a.buttons["watch-start"].waitForExistence(timeout: 5), "нет кнопки старта")
    }

    /// Дневник: список тренировок и карточка с подходами.
    func testDiary() {
        let a = launch(2)
        dump(a, "DIARY")
        let cell = a.cells.firstMatch
        if cell.waitForExistence(timeout: 8) {
            cell.tap(); sleep(3)
            dump(a, "DIARY-DETAIL")
        }
    }

    /// Прогресс: кольцо недели, календарь, тренировки/серия/время/ккал, уровень, вес.
    func testProgress() {
        let a = launch(4)
        dump(a, "PROGRESS")
    }

    /// Прогресс ниже первого экрана: цифры, уровень, вес.
    func testProgressScroll() {
        let a = launch(4)
        for i in 0..<3 { a.swipeUp(); sleep(1); dump(a, "PROGRESS-\(i)") }
    }

    /// Профиль: имя, цифры, уровень, язык, цель недели.
    func testProfile() {
        let a = launch(5)
        dump(a, "PROFILE")
    }

    /// Сигнал в настоящей тренировке: старт с часов, шаг засчитан, на отдыхе в последние секунды — бип.
    /// В эмуляторе не слышно, поэтому смотрим отладочную строку плеера (`voice-note`).
    func testSignals() {
        let a = launch(0)
        let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'"))
        for _ in 0..<12 where rows.count == 0 { XCUIDevice.shared.rotateDigitalCrown(delta: 0.6); sleep(1) }
        XCTAssertGreaterThan(rows.count, 0, "нет строк тренировок")
        rows.element(boundBy: 0).tap(); sleep(3)
        // Разминку выключаем: сигналы идут на заставке основной части (последние 3 секунды из 15).
        a.swipeUp(); sleep(1); a.swipeUp(); sleep(1)
        let warm = a.switches["watch-warm"]
        if warm.waitForExistence(timeout: 3) {
            print("WARM value='\(warm.value as? String ?? "?")' type=\(warm.elementType.rawValue)")
            if (warm.value as? String) == "1" { warm.tap(); sleep(1) }
        }
        a.swipeDown(); sleep(1); a.swipeDown(); sleep(1)
        let start = a.buttons["watch-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "нет «Старт»")
        start.tap()
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 12), "тренировка не началась")
        var note = ""
        // Заставка первой ступени говорит голосом («пять…один») — его на часах нет. Бип идёт на отдыхе,
        // поэтому засчитываем упражнение и ждём последние секунды отдыха.
        sleep(3)
        let next = a.buttons["next"]
        if next.exists { next.tap(); sleep(1) }
        for _ in 0..<30 {
            sleep(2)
            let n = a.staticTexts["voice-note"]
            note = n.exists ? n.label : ""
            if note.contains("сигнал") { break }
        }
        dump(a, "SIGNAL-STATE")
        out("WATCH signal note='\(note)'")
        XCTAssertTrue(note.contains("сигнал"), "сигнал не сработал: '\(note)'")
    }

    /// Экран «Звук»: переключатели на месте, «Проверить сигнал» включает бип.
    func testSound() {
        let a = launch(5)
        let row = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Звук'")).firstMatch
        for _ in 0..<12 where !row.exists { XCUIDevice.shared.rotateDigitalCrown(delta: 0.6); sleep(1) }
        dump(a, "PROFILE-BEFORE-SOUND")
        XCTAssertTrue(row.waitForExistence(timeout: 8), "в профиле нет строки «Звук»")
        row.tap(); sleep(3)
        dump(a, "SOUND")
        let test = a.descendants(matching: .any).matching(NSPredicate(format: "label == 'Проверить сигнал'")).firstMatch
        for _ in 0..<6 where !(test.exists && test.isHittable) { a.swipeUp(); sleep(1) }
        XCTAssertTrue(test.waitForExistence(timeout: 8), "нет кнопки «Проверить сигнал»")
        test.tap(); sleep(2)
        dump(a, "AFTER-TEST")
        let st = a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'сигнал' OR label BEGINSWITH 'нет файла' OR label == 'выключено'")).firstMatch
        XCTAssertTrue(st.waitForExistence(timeout: 5), "нет ответа на проверку сигнала")
        out("WATCH sound status='\(st.label)'")
    }
}
