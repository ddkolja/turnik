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
        for _ in 0..<4 where rows.count == 0 { a.swipeUp(); sleep(1) }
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
        for _ in 0..<4 where rows.count == 0 { a.swipeUp(); sleep(1) }
        XCTAssertGreaterThan(rows.count, 0, "нет строк тренировок")
        rows.element(boundBy: 0).tap(); sleep(3)
        dump(a, "CARD")
        let fav = a.buttons["watch-fav"]
        XCTAssertTrue(fav.waitForExistence(timeout: 10), "нет сердечка на карточке")
        out("WATCH card fav before=\(fav.label)")
        fav.tap(); sleep(2)
        out("WATCH card fav after=\(a.buttons["watch-fav"].label)")
        XCTAssertTrue(a.buttons["watch-start"].exists, "нет кнопки старта")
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
}
