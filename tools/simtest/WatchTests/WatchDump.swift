import XCTest

@MainActor
final class WatchDump: XCTestCase {
    // activate(), не launch(): приложение не перезапускается, видно настоящее состояние
    func testWatchDumpNoRelaunch() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik.watchkitapp")
        app.activate()
        sleep(2)
        print("=== WATCH \(Date()) ===")
        for e in app.descendants(matching: .any).allElementsBoundByIndex.prefix(60) where !e.label.isEmpty {
            print("\(e.elementType.rawValue): '\(e.label.prefix(70))'")
        }
        print("=== END ===")
    }
}
