import XCTest

@MainActor
final class T01Auth: XCTestCase {
    func testGrant() {
        let a = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        print("AUTH sheets=\(a.sheets.count) buttons=\(a.buttons.count)")
        for e in a.descendants(matching: .any).allElementsBoundByIndex.prefix(60) where !e.label.isEmpty || !e.identifier.isEmpty { print("AUTH \(e.elementType.rawValue) id='\(e.identifier)' '\(e.label.prefix(60))'") }
    }
}
