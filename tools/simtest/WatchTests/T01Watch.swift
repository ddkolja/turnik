import XCTest

@MainActor
final class T01Watch: XCTestCase {
    func out(_ t: String) { print(t); try? (t+"\n").write(toFile: "/tmp/sim_watch.txt", atomically: true, encoding: .utf8) }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); sleep(2); return a }
    func testReport() {
        let a = app()
        let s = a.descendants(matching: .any)["status"]; XCTAssertTrue(s.waitForExistence(timeout: 8))
        out("WATCH status=\(s.label) health=\(a.staticTexts["health"].label)")
    }
    func tap(_ id: String) { let b = app().buttons[id]; XCTAssertTrue(b.waitForExistence(timeout: 8), "нет кнопки \(id)"); b.tap(); sleep(1) }
    func testStart() {
        let a = app()
        if a.buttons["new"].waitForExistence(timeout: 3) { tap("new") } else { tap("start") }
        out("WATCH started status=\(a.descendants(matching: .any)["status"].firstMatch.label)")
    }
    func testDone() { let a = app()
        for _ in 0..<3 where !a.buttons["done"].isHittable { a.swipeUp() }
        tap("done"); out("WATCH status=\(a.descendants(matching: .any)["status"].firstMatch.label)") }
    func testReport2() { let a = app(); out("WATCH status=\(a.descendants(matching: .any)["status"].firstMatch.label) dur=\(a.staticTexts["summary-duration"].exists ? a.staticTexts["summary-duration"].label : "-")") }
    func testStepTitle() { let a = app()
        _ = a.staticTexts["step"].waitForExistence(timeout: 12)
        try? a.debugDescription.write(toFile: "/tmp/sim_watch_tree.txt", atomically: true, encoding: .utf8)
        XCTAssertTrue(a.staticTexts["step"].exists, "на часах нет шага")
        out("WATCH note=\(a.staticTexts["plan-note"].label) step=\(a.staticTexts["step"].label) progress=\(a.descendants(matching: .any)["progress"].firstMatch.label) status=\(a.descendants(matching: .any)["status"].firstMatch.label)") }
}
