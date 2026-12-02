import XCTest

@MainActor
final class Login2: XCTestCase {
    // Вход со свежим запуском: поля пусты, ничего не дописывается к прежним попыткам
    func testLoginFresh() throws {
        let env = ProcessInfo.processInfo.environment
        let email = try XCTUnwrap(env["REGRESSION_EMAIL"])
        let password = try XCTUnwrap(env["REGRESSION_PASSWORD"])
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik")
        app.terminate()
        app.launch()
        sleep(5)
        var f = app.textFields["Email"]
        if !f.exists { app.links["Профиль"].firstMatch.tap(); sleep(3); f = app.textFields["Email"] }
        XCTAssertTrue(f.waitForExistence(timeout: 10))
        f.tap(); f.typeText(email)
        let pw = app.secureTextFields["Пароль"]
        pw.tap()
        // Длинный пароль в защищённое поле уходит с потерями — печатаем кусками
        var rest = Substring(password)
        while !rest.isEmpty { let c = rest.prefix(4); rest = rest.dropFirst(4); pw.typeText(String(c)); usleep(150_000) }
        print("=== LEN === email \((f.value as? String ?? "").count)/\(email.count)")
        app.buttons["Войти"].firstMatch.tap()
        sleep(7)
        for e in app.staticTexts.allElementsBoundByIndex.prefix(12) where !e.label.isEmpty { print("=== T: \(e.label.prefix(80))") }
        let pv = app.secureTextFields["Пароль"].value as? String ?? "-"
        print("=== PW поле: \(pv.count) симв. из \(password.count)")
        print("=== RESULT === форма осталась: \(app.textFields["Email"].exists)")
    }
}
