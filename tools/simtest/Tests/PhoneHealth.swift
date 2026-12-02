import XCTest

@MainActor
final class PhoneHealth: XCTestCase {
    func testDump() {
        for id in ["com.apple.springboard", "com.apple.Health", "com.apple.HealthUI"] {
            let a = XCUIApplication(bundleIdentifier: id)
            print("PH \(id) state=\(a.state.rawValue)")
            if id == "com.apple.Health" { a.activate(); sleep(3) }
            for e in a.descendants(matching: .any).allElementsBoundByIndex.prefix(50) where !e.label.isEmpty { print("PH  \(e.elementType.rawValue) '\(e.label.prefix(70))'") }
        }
    }
}
