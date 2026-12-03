import XCTest

@MainActor
final class E2EPhone: XCTestCase {
    func out(_ t: String) { print(t); try? (t + "\n").write(toFile: "/tmp/sim_e2e.txt", atomically: true, encoding: .utf8) }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.activate(); sleep(1); return a }
    func scrollTo(_ el: XCUIElement) { let a = app(); for _ in 0..<4 where !el.isHittable { a.swipeUp() } }

    func testLoginPickFinish() {
        let a = app()
        if a.buttons["logout"].waitForExistence(timeout: 2) == false {
            let e = a.textFields["login-email"]; XCTAssertTrue(e.waitForExistence(timeout: 8), "нет экрана входа")
            e.tap(); e.typeText("qa@local.test")
            let p = a.secureTextFields["login-password"]; p.tap(); sleep(2); p.typeText("qapass123")
            out("PHONE typed email=\(e.value as? String ?? "?") passwordLen=\((p.value as? String ?? "").count)")
            a.buttons["login-button"].tap()
        }
        let list = a.collectionViews["workouts-list"].exists || a.otherElements["workouts-list"].waitForExistence(timeout: 10) || a.buttons["logout"].waitForExistence(timeout: 10)
        XCTAssertTrue(list, "после входа нет экрана тренировок; ошибка входа: \(a.staticTexts["login-error"].exists ? a.staticTexts["login-error"].label : "-")")
        let search = a.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "нет поиска")
        for _ in 0..<3 where !a.keyboards.firstMatch.exists { search.tap(); _ = a.keyboards.firstMatch.waitForExistence(timeout: 4) }
        search.typeText("Дьявольский")
        let row = a.buttons["workout-mbw-devil-s-mix"]
        if !row.waitForExistence(timeout: 10) { try? a.debugDescription.write(toFile: "/tmp/sim_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(row.exists, "после входа нет списка тренировок")
        row.tap()
        XCTAssertTrue(a.staticTexts["step"].waitForExistence(timeout: 8), "тренировка не началась")
        out("PHONE started step=\(a.staticTexts["step"].label) progress=\(a.descendants(matching: .any)["progress"].label)")
        // отметить два шага, затем завершить
        for _ in 0..<2 { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        out("PHONE after2 step=\(a.staticTexts["step"].label)")
    }

    func testFinishAndDone() {
        let a = app()
        if a.buttons["pause"].waitForExistence(timeout: 3) { a.buttons["pause"].tap(); sleep(1) }
        let f = a.buttons["finish"]; XCTAssertTrue(f.waitForExistence(timeout: 8)); f.tap()
        sleep(1); for q in [a.sheets.buttons["Завершить тренировку"], a.alerts.buttons["Завершить тренировку"]] where q.exists { q.tap(); break }
        XCTAssertTrue(a.staticTexts["summary-duration"].waitForExistence(timeout: 8), "нет итога")
        sleep(2)
        let note = a.staticTexts["submit-note"].exists ? a.staticTexts["submit-note"].label : "-"
        out("PHONE summary=\(a.staticTexts["summary-duration"].label) note=\(note)")
        let d = a.buttons["done"]; XCTAssertTrue(d.waitForExistence(timeout: 5)); d.tap(); sleep(1)
        out("PHONE after-done list=\(a.buttons["logout"].waitForExistence(timeout: 5)) note=\(note)")
    }
}
