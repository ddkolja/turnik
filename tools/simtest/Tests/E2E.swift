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

    /// Новые кнопки телефонного плеера: ввод числа, ±10 с в упражнении, ±15 с на отдыхе. Запускать на идущей тренировке.
    func testAdjustAndEdit() {
        let a = app()
        func num(_ id: String) -> Int { Int(a.descendants(matching: .any)[id].label) ?? -1 }
        // дойти до упражнения на повторы
        for _ in 0..<6 where !a.buttons["reps-plus"].exists { let n = a.buttons["next"]; if n.waitForExistence(timeout: 2) { n.tap(); sleep(1) } }
        XCTAssertTrue(a.buttons["reps-plus"].waitForExistence(timeout: 5), "не нашли упражнение на повторы")
        let before = num("reps"); a.buttons["reps-plus"].tap(); sleep(1)
        XCTAssertEqual(num("reps"), before + 1, "кнопка + не меняет повторы")
        a.descendants(matching: .any)["reps"].tap()
        let input = a.textFields["reps-input"]; XCTAssertTrue(input.waitForExistence(timeout: 3), "нет поля ввода числа")
        input.typeText("23"); a.buttons["reps-input-done"].tap(); sleep(1)
        XCTAssertEqual(num("reps"), 23, "ввод числа не применился")
        out("PHONE reps before=\(before) typed=23 shown=\(num("reps"))")
        let snd = a.buttons["sound"]; XCTAssertTrue(snd.exists, "нет кнопки звука")
        snd.tap(); XCTAssertEqual(a.buttons["sound"].label, "Включить звук"); a.buttons["sound"].tap()
        XCTAssertEqual(a.buttons["sound"].label, "Выключить звук", "звук не вернулся")
        let add = a.buttons["weight-add"]; XCTAssertTrue(add.waitForExistence(timeout: 3), "нет «+ кг»"); add.tap(); sleep(1)
        a.buttons["weight-plus"].tap(); sleep(1)
        XCTAssertEqual(a.staticTexts["weight"].label, "5 кг", "вес не 5 кг")
        out("PHONE weight=\(a.staticTexts["weight"].label)")
        let plus = a.buttons["time-plus"]
        if plus.exists {
            let t0 = a.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+:[0-9]{2}")).allElementsBoundByIndex.map(\.label)
            plus.tap(); sleep(1)
            let t1 = a.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+:[0-9]{2}")).allElementsBoundByIndex.map(\.label)
            out("PHONE times before=\(t0) after=\(t1)")
        }
        a.buttons["next"].tap(); sleep(1)
        let rp = a.buttons["rest-plus"]
        if rp.waitForExistence(timeout: 3) {
            let r0 = num("rest-value"); rp.tap(); sleep(1); let r1 = num("rest-value")
            XCTAssertGreaterThan(r1, r0 + 10, "+15 не удлинило отдых: \(r0) → \(r1)")
            a.buttons["rest-minus"].tap(); sleep(1)
            out("PHONE rest \(r0) → \(r1) → \(num("rest-value"))")
        }
    }
}
