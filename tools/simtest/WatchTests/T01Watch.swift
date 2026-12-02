import XCTest

@MainActor
final class T01Watch: XCTestCase {
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); sleep(2); return a }
    func testReport() {
        let a = app()
        let s = a.staticTexts["status"]; XCTAssertTrue(s.waitForExistence(timeout: 8))
        print("WATCH status=\(s.label) health=\(a.staticTexts["health"].label)")
    }
}
