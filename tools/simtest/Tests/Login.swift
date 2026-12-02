import XCTest

@MainActor
final class Login: XCTestCase {
    func testLoginAsQA() throws {
        let env = ProcessInfo.processInfo.environment
        let email = try XCTUnwrap(env["REGRESSION_EMAIL"], "нет REGRESSION_EMAIL")
        let password = try XCTUnwrap(env["REGRESSION_PASSWORD"], "нет REGRESSION_PASSWORD")

        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.launch()
        sleep(5)
        app.links["Профиль"].firstMatch.tap()
        sleep(3)

        let emailField = app.textFields["Email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 10), "нет поля Email — возможно, уже вошли")
        emailField.tap()
        emailField.typeText(email)
        let pw = app.secureTextFields["Пароль"]
        pw.tap()
        pw.typeText(password)
        app.buttons["Войти"].tap()
        sleep(6)

        let stillForm = app.textFields["Email"].exists
        print("=== RESULT ===")
        print("форма входа осталась: \(stillForm)")
        print("=== END ===")
        XCTAssertFalse(stillForm, "вход не удался: форма на месте")
    }
}
