import XCTest

@MainActor
final class Dump: XCTestCase {
    func testDumpPhone() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.activate()
        sleep(2)
        print("=== PHONE ===")
        for t in [XCUIElement.ElementType.button, .link, .staticText] {
            for e in app.descendants(matching: t).allElementsBoundByIndex.prefix(40) where !e.label.isEmpty {
                print("\(t.rawValue): '\(e.label.prefix(50))'")
            }
        }
        print("=== END ===")
    }
    func testOpenHiit() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.activate()
        sleep(2)
        let l = app.links.matching(NSPredicate(format: "label BEGINSWITH 'HIIT-ЖИРОСЖИГАТЕЛЬ'")).firstMatch
        XCTAssertTrue(l.waitForExistence(timeout: 5))
        l.tap()
        sleep(4)
        try testDumpPhone()
    }
}
