import XCTest

/// Заканчивает идущую на телефоне тренировку без записи, чтобы вернуться к разделам.
@MainActor
final class PlayerExit: XCTestCase {
    private func dumpSheet(_ a: XCUIApplication, _ tag: String) {
        print("=== \(tag) sheets=\(a.sheets.count) buttons=\(a.buttons.count)")
        for s in a.sheets.allElementsBoundByIndex {
            for b in s.buttons.allElementsBoundByIndex { print("PS \(tag) '\(b.label)' hit=\(b.isHittable)") }
            for t in s.staticTexts.allElementsBoundByIndex { print("PS \(tag) text '\(t.label.prefix(60))'") }
        }
    }

    func testExitPhone() {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2")
        a.activate(); sleep(2)
        dumpSheet(a, "START")
        // Если уже открыт вопрос «Выйти без сохранения?» — жмём подтверждение в нём.
        for s in a.sheets.allElementsBoundByIndex {
            for b in s.buttons.allElementsBoundByIndex where b.label.uppercased().contains("ВЫЙТИ") {
                print("PS confirm '\(b.label)'"); b.tap(); sleep(3)
            }
        }
        dumpSheet(a, "AFTER-CONFIRM")
        // Иначе: пауза → «Выйти без сохранения» → подтверждение.
        if a.buttons["pause"].waitForExistence(timeout: 3) {
            a.buttons["pause"].tap(); sleep(2)
            let out = a.buttons["discard"]
            if out.waitForExistence(timeout: 5) { out.tap(); sleep(2) }
            dumpSheet(a, "CONFIRM-SHEET")
            for s in a.sheets.allElementsBoundByIndex {
                for b in s.buttons.allElementsBoundByIndex where b.label.uppercased().contains("ВЫЙТИ") {
                    print("PS confirm2 '\(b.label)'"); b.tap(); sleep(3)
                }
            }
        }
        dumpSheet(a, "FINAL")
    }
}
