import XCTest

/// Окно доступа к «Здоровью» появляется поверх приложения после старта тренировки и блокирует всё.
/// Тест закрывает его кнопкой «Запретить» — для прогонов без Health на симуляторе этого достаточно.
@MainActor
final class HealthDeny: XCTestCase {
    func testDeny() {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik2")
        app.activate(); sleep(2)
        for e in app.descendants(matching: .any).allElementsBoundByIndex.prefix(80) where !e.label.isEmpty {
            print("HDA \(e.elementType.rawValue) '\(e.label.prefix(60))'")
        }
        for label in ["Запретить", "Не разрешать", "Don't Allow", "Don’t Allow"] {
            let b = app.buttons[label]
            if b.exists && b.isHittable {
                print("HD tapping \(label) in app")
                b.tap(); sleep(2)
                return
            }
        }
        XCTFail("окно здоровья не найдено")
    }
}
