import XCTest

/// Поведение экрана тренировки на образце (`TURNIK_DEMO`): повторы колёсиком только в режиме правки (T-50),
/// страницы листаются в сторону, а не колёсиком (T-51), стороны и круг подписаны (T-52, T-47).
@MainActor
final class PlayBehaviour: XCTestCase {
    private func launch(_ kind: String) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
        app.launchEnvironment["TURNIK_DEMO"] = kind
        app.launch()
        XCTAssertTrue(app.staticTexts["step"].firstMatch.waitForExistence(timeout: 20), kind)
        sleep(1)
        return app
    }
    private func text(_ app: XCUIApplication, _ id: String) -> String { app.descendants(matching: .any)[id].firstMatch.label }
    private func turn(_ d: CGFloat) { XCUIDevice.shared.rotateDigitalCrown(delta: d); sleep(1) }

    func testCrownNeedsEditMode() {
        let app = launch("work")
        XCTAssertEqual(text(app, "reps"), "12")
        turn(1.0); turn(-2.0)
        XCTAssertEqual(text(app, "reps"), "12", "колёсико без нажатия на число изменило повторы")
        XCTAssertTrue(app.staticTexts["step"].isHittable, "колёсико перелистнуло экран")
        app.buttons["reps"].tap()
        XCTAssertTrue(app.buttons["reps-done"].waitForExistence(timeout: 3), "нажатие на число не открыло правку")
        XCTAssertFalse(app.buttons["next"].exists, "в правке остаётся кнопка «сделал»")
        turn(1.0)
        app.buttons["reps-done"].tap(); sleep(1)
        let after = text(app, "reps")
        XCTAssertNotEqual(after, "12", "подтверждённое число не записалось")
        turn(1.0)
        XCTAssertEqual(text(app, "reps"), after, "после подтверждения колёсико всё ещё меняет число")
    }

    func testRestRepsNeedEditMode() {
        let app = launch("rest")
        let before = text(app, "prep-value")
        turn(1.0)
        XCTAssertEqual(text(app, "prep-value"), before)
        app.buttons["prep-value"].tap()
        XCTAssertTrue(app.buttons["reps-done"].waitForExistence(timeout: 3))
        turn(1.0)
        app.buttons["reps-done"].tap(); sleep(1)
        XCTAssertNotEqual(text(app, "prep-value"), before)
    }

    func testPagesSwipeSideways() {
        for kind in ["work", "rest", "pause"] {
            let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
            app.launchEnvironment["TURNIK_DEMO"] = kind
            app.launch(); sleep(2)
            // Указатель страниц на часах — элемент со значением «page 1 of 3».
            let dots = app.otherElements.matching(NSPredicate(format: "value BEGINSWITH 'page '")).firstMatch
            XCTAssertTrue(dots.exists, "\(kind): нет указателя экрана")
            let first = dots.value as? String ?? ""
            turn(2.0)
            XCTAssertEqual(dots.value as? String ?? "", first, "\(kind): колёсико листает экраны")
            app.swipeLeft(); sleep(1)
            XCTAssertNotEqual(dots.value as? String ?? "", first, "\(kind): свайп в сторону не листает")
            app.terminate()
        }
    }

    func testSidesAndRound() {
        var app = launch("sides")
        XCTAssertEqual(text(app, "reps"), "20", "повторы на две стороны — суммой")
        XCTAssertEqual(app.buttons["side-left"].label, "10 лев."); XCTAssertEqual(app.buttons["side-right"].label, "10 прав.")
        // Нажали на правую — меняется только она.
        app.buttons["side-right"].tap(); XCTAssertTrue(app.buttons["reps-done"].waitForExistence(timeout: 3), "правка стороны не открылась")
        for _ in 0..<2 { app.buttons["reps-minus"].tap() }
        XCTAssertEqual(app.buttons["side-left"].label, "10 лев."); XCTAssertEqual(app.buttons["side-right"].label, "8 прав.")
        app.buttons["reps-done"].tap(); sleep(1)
        XCTAssertEqual(text(app, "reps"), "18", "сумма сторон после правки")
        for id in ["side-left", "side-right", "set"] { let f = app.descendants(matching: .any)[id].firstMatch.frame; XCTAssertTrue(app.windows.firstMatch.frame.contains(f), "\(id) вне экрана: \(f)") }
        XCTAssertEqual(text(app, "round"), "1/3", "слова «круг» на часах нет (владелец)")
        app.terminate()
        app = launch("restsides")
        XCTAssertEqual(text(app, "prep-value"), "20")
        XCTAssertEqual(text(app, "prep-sides"), "10/10")
        XCTAssertEqual(text(app, "rest-value"), "84", "отдых — в секундах")
        XCTAssertEqual(text(app, "set"), "Дальше", "в «Дальше» не должно быть номера круга")
    }

    /// T-48: картинки по бокам числа — только когда они есть и включены; пустых мест не остаётся.
    func testIllustrations() {
        var app = launch("work")
        XCTAssertFalse(app.images["art-start"].exists, "без картинок на экране что-то от них осталось")
        let name = app.staticTexts["step"].frame
        app.terminate()
        app = launch("art")
        let a = app.images["art-start"], b = app.images["art-end"], n = app.buttons["reps"]
        XCTAssertTrue(a.exists && b.exists, "картинок нет")
        XCTAssertLessThanOrEqual(a.frame.maxX, n.frame.minX); XCTAssertGreaterThanOrEqual(b.frame.minX, n.frame.maxX)
        XCTAssertEqual(app.staticTexts["step"].frame, name, "картинки изменили название")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(a.frame) && app.windows.firstMatch.frame.contains(b.frame))
        n.tap()
        XCTAssertTrue(app.buttons["reps-plus"].waitForExistence(timeout: 3), "в правке нужны «− +»")
        app.terminate()
        let off = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
        off.launchEnvironment["TURNIK_DEMO"] = "art"; off.launchArguments = ["-watchArt", "NO"]
        off.launch()
        XCTAssertTrue(off.staticTexts["step"].waitForExistence(timeout: 20)); sleep(1)
        XCTAssertFalse(off.images["art-start"].exists, "выключенные картинки показаны")
        XCTAssertTrue(off.buttons["reps-plus"].exists)
    }
}
