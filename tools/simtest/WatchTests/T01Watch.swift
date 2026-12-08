import XCTest

@MainActor
final class T01Watch: XCTestCase {
    func out(_ t: String) { print(t); try? (t+"\n").write(toFile: "/tmp/sim_watch.txt", atomically: true, encoding: .utf8) }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); sleep(2); return a }
    func testReport() {
        let a = app()
        let s = a.descendants(matching: .any)["status"]; XCTAssertTrue(s.waitForExistence(timeout: 8))
        out("WATCH status=\(s.label) health=\(a.staticTexts["health"].label)")
    }
    func tap(_ id: String) { let b = app().buttons[id]; XCTAssertTrue(b.waitForExistence(timeout: 8), "нет кнопки \(id)"); b.tap(); sleep(1) }
    func testStart() {
        let a = app()
        if a.buttons["new"].waitForExistence(timeout: 3) { tap("new") } else { tap("start") }
        out("WATCH started status=\(a.descendants(matching: .any)["status"].firstMatch.label)")
    }
    func testDone() { let a = app()
        for _ in 0..<3 where !a.buttons["done"].isHittable { a.swipeUp() }
        tap("done"); out("WATCH status=\(a.descendants(matching: .any)["status"].firstMatch.label)") }
    func testReport2() { let a = app(); out("WATCH status=\(a.descendants(matching: .any)["status"].firstMatch.label) dur=\(a.staticTexts["summary-duration"].exists ? a.staticTexts["summary-duration"].label : "-")") }
    func testStepTitle() { let a = app()
        _ = a.staticTexts["step"].waitForExistence(timeout: 12)
        try? a.debugDescription.write(toFile: "/tmp/sim_watch_tree.txt", atomically: true, encoding: .utf8)
        XCTAssertTrue(a.staticTexts["step"].exists, "на часах нет шага")
        out("WATCH note=\(a.staticTexts["plan-note"].label) step=\(a.staticTexts["step"].label) progress=\(a.descendants(matching: .any)["progress"].firstMatch.label) status=\(a.descendants(matching: .any)["status"].firstMatch.label)") }
    /// Часы без телефона: список → карточка → старт, дальше идёт шаг плана. Токен часы получили от телефона заранее.
    func testStandaloneStart() { let a = app()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")).firstMatch
        for _ in 0..<5 where !row.waitForExistence(timeout: 6) { a.swipeUp() }
        XCTAssertTrue(row.exists, "на часах нет списка тренировок")
        for _ in 0..<4 where !row.isHittable { a.swipeUp() }
        row.tap()
        let go = a.buttons["watch-start"]
        XCTAssertTrue(go.waitForExistence(timeout: 10), "на часах нет карточки с «Старт»")
        for _ in 0..<6 where !go.isHittable { a.swipeUp() }
        go.tap()
        XCTAssertFalse(a.buttons["Тренироваться без сети"].waitForExistence(timeout: 3), "связь есть, а часы предупреждают")
        _ = a.staticTexts["step"].waitForExistence(timeout: 12)
        try? a.debugDescription.write(toFile: "/tmp/sim_watch_tree.txt", atomically: true, encoding: .utf8)
        XCTAssertTrue(a.staticTexts["step"].exists, "с часов тренировка не началась")
        out("WATCH standalone step=\(a.staticTexts["step"].label)") }
    /// С часов: пропустить отдых, «сделано», «назад» — и видно, что подход уже засчитан.
    func testPairActions() { let a = app()
        let next = a.buttons["next"]; XCTAssertTrue(next.waitForExistence(timeout: 10), "на часах нет большой кнопки")
        next.tap(); sleep(3)   // пропустить отдых
        next.tap(); sleep(3)   // сделано
        let back = a.buttons["back"]; XCTAssertTrue(back.waitForExistence(timeout: 5), "нет «назад»"); back.tap(); sleep(3)
        let mark = a.staticTexts["recorded"]
        XCTAssertTrue(mark.exists, "на часах после «назад» не сказано, что засчитано")
        out("WATCH \(a.staticTexts["step"].label): \(mark.label)") }
    /// Сервер заморожен: старт с часов предупреждает, «без сети» начинает тренировку.
    func testOfflineAsk() { let a = app()
        let row = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")).firstMatch
        for _ in 0..<5 where !row.waitForExistence(timeout: 6) { a.swipeUp() }
        XCTAssertTrue(row.exists, "без сети на часах нет списка")
        for _ in 0..<4 where !row.isHittable { a.swipeUp() }
        row.tap()
        let start = a.buttons["watch-start"]; XCTAssertTrue(start.waitForExistence(timeout: 30), "без сети на часах нет карточки")
        for _ in 0..<6 where !start.isHittable { a.swipeUp() }
        start.tap()
        let go = a.buttons["Тренироваться без сети"]
        if !go.waitForExistence(timeout: 30) { try? a.debugDescription.write(toFile: "/tmp/sim_watch_tree.txt", atomically: true, encoding: .utf8) }
        XCTAssertTrue(go.exists, "на часах не предупредили")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/off_watch.png"))
        for _ in 0..<4 where !go.isHittable { a.swipeUp() }
        go.tap()
        XCTAssertTrue(a.buttons["next"].waitForExistence(timeout: 20), "без сети тренировка на часах не началась")
        out("WATCH offline started") }
}
