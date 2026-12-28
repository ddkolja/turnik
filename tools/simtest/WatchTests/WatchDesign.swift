import XCTest

/// Кадры и нажатия по координатам: на часах XCUITest не всегда доносит нажатие до кнопки в плеере,
/// а координатный тап по её центру доходит. Печатает рамки элементов — по ним видно, не налезают ли блоки.
@MainActor
final class WatchDesign: XCTestCase {
    private func app(_ relaunch: Bool, section: Int = 0) -> XCUIApplication {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
        if relaunch { a.launchArguments = ["-section", "\(section)"]; a.launch(); sleep(3) } else { a.activate(); sleep(2) }
        return a
    }

    private func frames(_ a: XCUIApplication, _ tag: String) {
        print("=== \(tag) window=\(a.windows.firstMatch.frame)")
        for id in ["step", "reps", "rest-value", "side", "next", "pause", "back", "progress"] {
            let e = a.descendants(matching: .any)[id]
            if e.exists { print("FR \(tag) \(id) frame=\(e.frame) label='\(e.label.prefix(40))'") }
        }
        for e in a.descendants(matching: .any).allElementsBoundByIndex.prefix(25) where !e.label.isEmpty {
            print("EL \(tag) \(e.elementType.rawValue) '\(e.label.prefix(50))' \(e.frame)")
        }
    }

    /// Старт тренировки с часов (разминку выключаем, чтобы сразу основная часть).
    func testStart() {
        let a = app(true)
        let rows = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'"))
        for _ in 0..<12 where rows.count == 0 { XCUIDevice.shared.rotateDigitalCrown(delta: 0.6); sleep(1) }
        XCTAssertGreaterThan(rows.count, 0, "нет строк")
        rows.element(boundBy: 0).tap(); sleep(3)
        let warm = a.descendants(matching: .any)["watch-warm"]
        if warm.exists, (warm.value as? String) == "1" { warm.tap(); sleep(1) }
        let start = a.buttons["watch-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10), "нет старта")
        start.tap(); sleep(3)
        frames(a, "EXERCISE")
    }

    /// Нажать главную кнопку по координатам (без перезапуска приложения — тренировка продолжается).
    func testTapNext() {
        let a = app(false)
        let next = a.buttons["next"]
        if next.waitForExistence(timeout: 5) {
            let f = next.frame
            a.coordinate(withNormalizedOffset: CGVector(dx: f.midX / a.windows.firstMatch.frame.width, dy: f.midY / a.windows.firstMatch.frame.height)).tap()
        }
        sleep(2)
        frames(a, "AFTER-NEXT")
    }

    /// Только кадры текущего экрана.
    func testFrames() {
        frames(app(false), "NOW")
    }

    /// Переключение разделов свайпом: должен смениться экран, а не открыться меню.
    func testSwipe() {
        let a = app(false)
        let texts = { a.staticTexts.allElementsBoundByIndex.prefix(4).map(\.label) }
        print("=== SWIPE before", texts())
        a.swipeLeft(); sleep(2)
        print("=== SWIPE after-left", texts())
        a.swipeLeft(); sleep(2)
        print("=== SWIPE after-left2", texts())
        a.swipeRight(); sleep(2)
        print("=== SWIPE after-right", texts())
    }
}
