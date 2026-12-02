import XCTest

@MainActor
final class Scenario: XCTestCase {
    private func stamp(_ s: String) { print("=== \(ISO8601DateFormatter().string(from: Date())) \(s)") }

    /// Старт HIIT на телефоне → пауза → «Выйти без сохранения» → «ВЫЙТИ». Время каждого шага в вывод.
    func testStartPauseDiscard() throws {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.activate()
        sleep(2)
        let hiit = app.links.matching(NSPredicate(format: "label BEGINSWITH 'HIIT-ЖИРОСЖИГАТЕЛЬ'")).firstMatch
        XCTAssertTrue(hiit.waitForExistence(timeout: 8), "нет карточки HIIT")
        hiit.tap()
        let begin = app.buttons["НАЧАТЬ ТРЕНИРОВКУ"].firstMatch
        XCTAssertTrue(begin.waitForExistence(timeout: 8), "нет «НАЧАТЬ ТРЕНИРОВКУ»")
        begin.tap()
        let go = app.buttons["СТАРТ"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 8), "нет «СТАРТ»")
        go.tap()
        stamp("START tapped")
        sleep(25)
        let pause = app.buttons["ПАУЗА"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 8), "нет «ПАУЗА»")
        pause.tap()
        stamp("PAUSE tapped")
        sleep(3)
        let discard = app.buttons["Выйти без сохранения"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 8), "нет «Выйти без сохранения»")
        discard.tap()
        let ok = app.buttons["ВЫЙТИ"].firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 8), "нет подтверждения ВЫЙТИ")
        stamp("EXIT confirm shown")
        ok.tap()
        stamp("EXIT tapped")
        sleep(3)
        print("=== плеер на экране: \(app.buttons["Дальше"].exists)")
    }
}
