import XCTest

@MainActor
final class T01Auth: XCTestCase {
    func testGrant() {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); sleep(3)
        for e in a.descendants(matching: .any).allElementsBoundByIndex.prefix(60) where !e.label.isEmpty { print("AUTH \(e.elementType.rawValue): '\(e.label.prefix(60))'") }
    }
    func testTapAll() {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); sleep(2)
        for name in ["Включить все категории", "Turn On All", "Разрешить", "Allow"] {
            let b = a.buttons[name]; if b.waitForExistence(timeout: 2) { b.tap(); print("AUTH tapped \(name)"); sleep(1) }
        }
        a.swipeUp(); sleep(1)
        for name in ["Разрешить", "Allow", "Готово", "Done"] {
            let b = a.buttons[name]; if b.waitForExistence(timeout: 2) { b.tap(); print("AUTH tapped \(name)"); sleep(1) }
        }
    }
}
