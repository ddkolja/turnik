import XCTest

@MainActor
final class T01Phone: XCTestCase {
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.activate(); sleep(2); return a }
    func tap(_ id: String) { let b = app().buttons[id]; XCTAssertTrue(b.waitForExistence(timeout: 8), "нет кнопки \(id)"); b.tap(); sleep(1) }
    func status() -> String { app().staticTexts["status"].label }
    func testA_startPause() { let a = app(); tap(a.buttons["start"].exists ? "start" : "new"); tap("pause"); print("PHONE status=\(status())") }
    func testB_discard() { tap("discard"); print("PHONE status=\(status())") }
    func testC_new() { tap("new"); print("PHONE reset") }
    func testD_report() { print("PHONE status=\(status()) health=\(app().staticTexts["health"].label)") }
}
