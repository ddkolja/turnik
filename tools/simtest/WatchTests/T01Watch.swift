import XCTest

@MainActor
final class T01Watch: XCTestCase {
    func out(_ t: String) { print(t); try? (t+"\n").write(toFile: "/tmp/sim_watch.txt", atomically: true, encoding: .utf8) }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); sleep(2); return a }
    func testReport() {
        let a = app()
        let s = a.staticTexts["status"]; XCTAssertTrue(s.waitForExistence(timeout: 8))
        out("WATCH status=\(s.label) health=\(a.staticTexts["health"].label)")
    }
    func tap(_ id: String) { let b = app().buttons[id]; XCTAssertTrue(b.waitForExistence(timeout: 8), "нет кнопки \(id)"); b.tap(); sleep(1) }
    func testStart() {
        let a = app()
        if a.buttons["new"].waitForExistence(timeout: 3) { tap("new") } else { tap("start") }
        out("WATCH started status=\(a.staticTexts["status"].label)")
    }
    func testDone() { let a = app()
        for _ in 0..<3 where !a.buttons["done"].isHittable { a.swipeUp() }
        tap("done"); out("WATCH status=\(a.staticTexts["status"].label)") }
    func testReport2() { let a = app(); out("WATCH status=\(a.staticTexts["status"].label) dur=\(a.staticTexts["summary-duration"].exists ? a.staticTexts["summary-duration"].label : "-")") }
    func testStepTitle() { let a = app()
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 10), "на часах нет шага")
        out("WATCH note=\(a.staticTexts["plan-note"].label) step=\(a.staticTexts["step"].label) progress=\(a.staticTexts["progress"].label) status=\(a.staticTexts["status"].label)") }
}
