import XCTest

@MainActor
final class Explore: XCTestCase {
    func testConfirmExit() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.activate()
        sleep(2)
        let ok = app.buttons["ВЫЙТИ"].firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 5), "нет подтверждения ВЫЙТИ")
        ok.tap()
        sleep(4)
        print("=== AFTER ===")
        print("плеер на экране: \(app.buttons["Дальше"].exists), URL-признак 'Назад': \(app.buttons["Назад"].exists)")
        print("=== END ===")
    }
}
