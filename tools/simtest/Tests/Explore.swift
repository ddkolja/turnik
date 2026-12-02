import XCTest

final class Explore: XCTestCase {
    func testDumpFirstScreen() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.launch()
        sleep(6)
        print("=== TREE ===")
        print(app.debugDescription)
        print("=== END ===")
    }
}
