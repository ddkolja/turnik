import XCTest

@MainActor
final class WatchExplore: XCTestCase {
    func testWatchNow() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik.watchkitapp")
        app.launch()
        sleep(4)
        print("=== WATCH ===")
        for e in app.descendants(matching: .any).allElementsBoundByIndex.prefix(40) where !e.label.isEmpty {
            print("\(e.elementType.rawValue): '\(e.label.prefix(70))'")
        }
        print("=== END ===")
    }
}
