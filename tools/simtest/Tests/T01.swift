import XCTest

@MainActor
final class T01Phone: XCTestCase {
    func out(_ t: String) { print(t); try? (t+"\n").write(toFile: "/tmp/sim_phone.txt", atomically: true, encoding: .utf8) }
    func app() -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2"); a.activate(); sleep(2); return a }
    func tap(_ id: String) { let b = app().buttons[id]; XCTAssertTrue(b.waitForExistence(timeout: 8), "нет кнопки \(id)"); b.tap(); sleep(1) }

    /// Подтверждение в диалоге (sheet или alert); кнопка на экране паузы называется так же, поэтому берём последнюю найденную.
    func confirm(_ a: XCUIApplication, _ label: String) {
        sleep(1)
        for q in [a.sheets.buttons[label], a.alerts.buttons[label]] where q.exists { q.tap(); sleep(1); return }
        if let b = a.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex.last { b.tap(); sleep(1) }
    }
    func status() -> String { let e = app().descendants(matching: .any)["status"]; return e.exists ? e.label : "-" }
    func testA_startPause() { let a = app(); tap(a.buttons["start"].exists ? "start" : "new"); tap("pause"); out("PHONE status=\(status())") }
    func testB_discard() { if app().buttons["pause"].waitForExistence(timeout: 2) { tap("pause") }; tap("discard"); confirm(app(), "Выйти без сохранения"); out("PHONE status=\(status())") }
    func testC_new() { tap("new"); out("PHONE reset") }
    func testD_report() { out("PHONE status=\(status()) health=\(app().staticTexts["health"].exists ? app().staticTexts["health"].label : "-")") }
    func testE_discardIfActive() { let a = app()
        if a.buttons["pause"].waitForExistence(timeout: 3) { tap("pause") }
        if a.buttons["discard"].waitForExistence(timeout: 5) { tap("discard"); confirm(a, "Выйти без сохранения") }
        out("PHONE status=\(status()) health=\(app().staticTexts["health"].exists ? app().staticTexts["health"].label : "-")") }
    func scrollTo(_ id: String) { let a = app(); for _ in 0..<3 where !a.buttons[id].isHittable { a.swipeUp() } }
    func testF_startFinish() { let a = app()
        if a.buttons["new"].waitForExistence(timeout: 2) { tap("new") } else if a.buttons["start"].exists { tap("start") }
        if a.buttons["pause"].waitForExistence(timeout: 3) { tap("pause") }
        tap("finish"); confirm(a, "Завершить тренировку")
        out("PHONE status=\(status()) dur=\(app().staticTexts["summary-duration"].label)") }
    func testI_newDump() { let a = app(); a.buttons["workout-new"].tap(); sleep(3); try? a.debugDescription.write(toFile: "/tmp/sim_phone_tree.txt", atomically: true, encoding: .utf8) }
    func testJ_historyDump() { let a = app(); a.tabBars.buttons["История"].tap(); sleep(4); out(a.staticTexts.allElementsBoundByIndex.map { $0.label }.joined(separator: " | ")) }
    func testK_tabs() { let a = app(); sleep(2); let t = a.tabBars.count; let btn = a.buttons.allElementsBoundByIndex.map { $0.label }.joined(separator: "|"); out("tabBars=\(t) buttons=\(btn)") }
    func testH_dump() { try? app().debugDescription.write(toFile: "/tmp/sim_phone_tree.txt", atomically: true, encoding: .utf8) }
    func testG_report2() { let a = app(); out("PHONE status=\(status()) dur=\(a.staticTexts["summary-duration"].exists ? a.staticTexts["summary-duration"].label : "-")") }
}
