import XCTest

/// Аудит часов: доходят ли нажатия, помещаются ли кнопки, что написано на каждом экране образца.
@MainActor
final class AuditWatch: XCTestCase {
    func note(_ id: String, _ ok: Bool?, _ t: String) { print("AUDIT|\(id)|\(ok == nil ? "не проверено" : ok! ? "работает" : "сломано")|\(t)") }
    func launch(_ kind: String?) -> XCUIApplication {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate()
        if let kind { a.launchEnvironment["TURNIK_DEMO"] = kind }
        a.launch(); sleep(4); return a
    }
    /// Чистый симулятор спрашивает доступ к «Здоровью» поверх приложения: пока окно висит, нажатия до Turnik не доходят.
    func testGrantHealth() {
        _ = launch("work"); let c = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        for i in 0..<10 {
            guard c.alerts.firstMatch.exists else { break }
            let sw = c.switches.allElementsBoundByIndex.filter { ($0.value as? String) == "0" }
            print("AUTH \(i) кнопки=\(c.buttons.allElementsBoundByIndex.map { "\($0.identifier)/\($0.label)" }) тумблеры=\(c.switches.allElementsBoundByIndex.map { "\($0.label)=\($0.value ?? "")" })")
            if let s = sw.first { s.tap(); sleep(1) }
            let cell = c.cells.matching(NSPredicate(format: "identifier CONTAINS 'ConfigureCell.Button'")).firstMatch
            if cell.exists { if !cell.isHittable { XCUIDevice.shared.rotateDigitalCrown(delta: 1); sleep(1) }; cell.tap(); sleep(3); continue }
            let b = c.buttons.matching(NSPredicate(format: "identifier CONTAINS 'ReviewButton' OR identifier CONTAINS 'NextButton' OR identifier CONTAINS 'DoneButton' OR identifier CONTAINS 'AllowButton' OR label IN {'Просмотр','Далее','Готово','Разрешить'}")).firstMatch
            if b.exists && b.isHittable { b.tap() } else { XCUIDevice.shared.rotateDigitalCrown(delta: 3); sleep(1); if i == 4 { print("AUTH дерево " + c.debugDescription.suffix(6000)) } }
            sleep(2)
        }
        note("часы-доступ", !c.alerts.firstMatch.exists, "окно «Здоровья» закрыто")
    }
    func testSystemAlert() {
        let a = launch(nil); _ = a.exists
        let c = XCUIApplication(bundleIdentifier: "com.apple.Carousel"); let al = c.alerts.firstMatch
        note("часы-системное окно", nil, al.exists ? al.descendants(matching: .any).allElementsBoundByIndex.prefix(25).map { "\($0.elementType.rawValue):\($0.identifier)/\($0.label) \($0.frame)" }.joined(separator: " ; ") : "окна нет")
    }
    func testTaps() {
        let a = launch("work"), n = a.buttons["reps"]
        note("Д-рамки", nil, "число \(n.frame) нажимается \(n.isHittable), окно \(a.windows.firstMatch.frame), сверху: \(a.alerts.count) окон")
        let b = n.label; n.tap(); sleep(2); note("Д5-нажатие tap", a.buttons["reps-done"].exists, "до \(b)")
        if !a.buttons["reps-done"].exists { n.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).press(forDuration: 0.12); sleep(2); note("Д5-нажатие press", a.buttons["reps-done"].exists, "долгим касанием") }
        let p = a.buttons["reps-plus"]; if p.exists { let v = a.descendants(matching: .any)["reps"].firstMatch.label; p.tap(); sleep(1); note("Д-«+»", a.descendants(matching: .any)["reps"].firstMatch.label != v, "\(v) → \(a.descendants(matching: .any)["reps"].firstMatch.label)") }
        try? a.debugDescription.write(toFile: "/tmp/audit_watch_work.txt", atomically: true, encoding: .utf8)
    }
    func testFrames() {
        for k in ["work", "rest", "pause", "sides", "restsides", "sets", "setsrest", "summary"] {
            let a = launch(k), w = a.windows.firstMatch.frame
            let els = a.buttons.allElementsBoundByIndex.filter { !$0.identifier.isEmpty }
            let bad = els.filter { !w.contains($0.frame) }
            note("Д4-рамки \(k)", els.isEmpty ? nil : bad.isEmpty, els.map { "\($0.identifier) \(Int($0.frame.width))×\(Int($0.frame.height))" }.joined(separator: ", ") + " | текст: " + a.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).joined(separator: " · "))
        }
    }
    func testLive() { let a = launch(nil); note("Д-вход", nil, "без входа на часах: \(a.staticTexts.allElementsBoundByIndex.prefix(10).map(\.label)) кнопки \(a.buttons.allElementsBoundByIndex.prefix(10).map(\.label))") }
}
