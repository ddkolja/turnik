import XCTest

/// Светлая тема и английский на всех экранах. Контраст считается по пикселям: фон — самый частый цвет рамки текста, буквы — самый далёкий от него.
extension Audit {
    private func lum(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func c(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * c(r) + 0.7152 * c(g) + 0.0722 * c(b)
    }
    func look(_ a: XCUIApplication, _ screen: String) {
        sleep(1); guard let cg = a.screenshot().image.cgImage else { return }
        let W = cg.width, H = cg.height; var px = [UInt8](repeating: 0, count: W * H * 4)
        guard let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
        guard let root = try? a.snapshot() else { return }
        let k = Double(W) / Double(root.frame.width), sw = root.frame.width, sh = root.frame.height
        var rus = Set<String>(), bad = [String](), cut = [String](), orange = [String](), n = 0
        func walk(_ e: XCUIElementSnapshot, _ dis: Bool) {
            let dis = dis || !e.isEnabled, t = e.label
            // идущая тренировка накрывает список тренировок: его строки остаются в дереве, но не видны
            if screen.hasSuffix("плеер") || screen.hasSuffix("пауза"), e.identifier.hasPrefix("workout-"), e.identifier != "workout-log-open" { return }
            if !t.isEmpty, e.elementType != .application, t.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil { rus.insert(t.prefix(50) + (e.identifier.isEmpty ? "" : " [\(e.identifier)]")) }
            let f = e.frame
            if e.elementType == .staticText || e.elementType == .button, !t.isEmpty, f.width > 3, f.height > 3 {
                if f.minX < -1 || f.maxX > sw + 1 { if f.minY >= 0, f.maxY <= sh { cut.append("\(t.prefix(30)) \(Int(f.minX))…\(Int(f.maxX))") } }
                if f.minX >= 0, f.maxX <= sw, f.minY >= 60, f.maxY <= sh - 90 {
                    var hist = [Int: Int](); let x0 = Int(f.minX * k), x1 = Int(f.maxX * k), y0 = Int(f.minY * k), y1 = Int(f.maxY * k)
                    for y in stride(from: y0, to: min(y1, H), by: 1) { for x in stride(from: x0, to: min(x1, W), by: 1) { let i = (y * W + x) * 4; hist[(Int(px[i]) >> 3) << 10 | (Int(px[i + 1]) >> 3) << 5 | Int(px[i + 2]) >> 3, default: 0] += 1 } }
                    func l(_ c: Int) -> Double { lum(Double((c >> 10) & 31) / 31, Double((c >> 5) & 31) / 31, Double(c & 31) / 31) }
                    if let bg = hist.max(by: { $0.value < $1.value })?.key {
                        let b = l(bg), best = hist.filter { $0.value >= 3 }.map { let v = l($0.key); return (max(v, b) + 0.05) / (min(v, b) + 0.05) }.max() ?? 1
                        n += 1
                        // оранжевый текст: самый далёкий от фона цвет рамки — оранжевый; мелкому тексту нужно 4,5
                        let far = hist.filter { $0.value >= 3 }.max { abs(l($0.key) - b) < abs(l($1.key) - b) }?.key ?? bg
                        let (r, g, bl) = ((far >> 10) & 31, (far >> 5) & 31, far & 31)
                        if r > g + 5, g >= bl, r > bl + 10, best < 4.5 { orange.append("\(t.prefix(30)) \(String(format: "%.1f", best))\(dis ? " (неактивно)" : "")") }
                        if e.elementType == .staticText, best < 2.5 { bad.append("\(t.prefix(30)) \(String(format: "%.1f", best))\(dis ? " (неактивно)" : "")") }
                    }
                }
            }
            for c in e.children { walk(c, dis) }
        }
        walk(root, false)
        note("вид \(screen)", bad.filter { !$0.contains("неактивно") }.isEmpty && cut.isEmpty, "текстов \(n); бледные: \(bad.prefix(8)); за краем: \(cut.prefix(5))")
        note("оранжевый \(screen)", orange.filter { !$0.contains("неактивно") }.isEmpty, "\(orange)")
        try? ("## \(screen)\n" + rus.sorted().joined(separator: "\n") + "\n").data(using: .utf8).map { d in
            let u = URL(fileURLWithPath: "/tmp/audit_look_\(screen.replacingOccurrences(of: " ", with: "_")).txt"); try d.write(to: u) }
    }
    func setLook(_ theme: String, _ lang: String) -> XCUIApplication {
        let a = enter(); a.buttons["tab-profile"].tap(); sleep(2)
        for id in ["theme-\(theme)", "lang-\(lang)"] { let b = a.buttons[id]; reveal(a, b); b.tap(); sleep(2) }
        return relaunch()
    }
    private func back(_ a: XCUIApplication) { let b = a.navigationBars.buttons.element(boundBy: 0); if b.exists, b.isHittable { b.tap(); sleep(1) } }

    func tour1(_ t: String) {
        continueAfterFailure = true; var a = app()
        for s in ["workouts", "exercises", "feed", "diary", "progress", "profile"] where a.buttons["tab-\(s)"].exists { a.buttons["tab-\(s)"].tap(); sleep(2); look(a, "\(t) \(s)"); a.swipeUp(velocity: .slow); look(a, "\(t) \(s) ниже") }
        a.buttons["tab-workouts"].tap(); sleep(1)
        for s in ["nav-programs", "nav-complexes", "nav-users", "nav-routines"] { a = relaunch(); a.buttons[s].tap(); sleep(3); look(a, "\(t) \(s)")
            if s == "nav-programs" { by(a, "program-").firstMatch.tap(); sleep(2); look(a, "\(t) программа") }
            if s == "nav-routines" { by(a, "practice-").firstMatch.tap(); sleep(2); look(a, "\(t) практика"); by(a, "routine-").firstMatch.tap(); sleep(2); look(a, "\(t) разминка") } }
    }
    func tour2(_ t: String) {
        continueAfterFailure = true
        for id in ["profile-edit", "profile-steps", "profile-body", "profile-gyms", "profile-quiet", "profile-onboarding", "integration-devices"] { let a = relaunch(); if openProfile(a, id) { look(a, "\(t) \(id)") } }
        for id in ["workout-new", "workout-log", "workout-volume"] { let a = relaunch(); a.buttons["workout-add"].tap(); let b = a.buttons[id]; _ = b.waitForExistence(timeout: 4); b.tap(); sleep(2); look(a, "\(t) \(id)")
            if id == "workout-volume" { if a.buttons["vol-drop"].exists { a.buttons["vol-drop"].tap(); sleep(1); a.buttons["vol-drop-ok"].firstMatch.tap(); sleep(1) }; a.buttons["vol-pick"].tap(); sleep(2); look(a, "\(t) выбор"); by(a, "vol-ex-").firstMatch.tap(); sleep(1); reveal(a, a.buttons["vol-start"]); a.buttons["vol-start"].tap(); sleep(1); look(a, "\(t) сумма идёт") } }
        let a = relaunch(); a.buttons["filters-open"].tap(); sleep(2); look(a, "\(t) фильтры")
    }
    func tour3(_ t: String) {
        continueAfterFailure = true
        let a = relaunch(); let r = by(a, "workout-").matching(NSPredicate(format: "NOT identifier IN {'workout-add','workout-new','workout-log','workout-volume'}")).firstMatch; _ = r.waitForExistence(timeout: 10); r.tap(); sleep(3); look(a, "\(t) карточка")
        let i = firstItem(a); look(a, "\(t) карточка ниже"); i.tap(); sleep(2); look(a, "\(t) правка упражнения"); if a.buttons["ee-done"].exists { a.buttons["ee-done"].tap(); sleep(1) }
        reveal(a, a.buttons["card-start"]); a.buttons["card-start"].tap(); sleep(6); look(a, "\(t) плеер")
        if a.buttons["edit-plan"].exists { a.buttons["edit-plan"].tap(); sleep(2); look(a, "\(t) правка плана"); a.buttons["pe-done"].tap(); sleep(1) }
        if a.buttons["player-settings"].exists { a.buttons["player-settings"].tap(); sleep(2); look(a, "\(t) настройки"); a.buttons["snd-done"].tap(); sleep(1) }
        a.buttons["pause"].tap(); sleep(1); look(a, "\(t) пауза")
    }
    /// На втором симуляторе могла остаться чужая учётка: выйти, дальше enter() войдёт под своей.
    func testL00Logout() { let a = app(); sleep(3); if playing(a) { quit(a) }; guard a.buttons["tab-profile"].exists else { return }; a.buttons["tab-profile"].tap(); sleep(2)
        let l = a.buttons["profile-logout"]; reveal(a, l); l.tap(); sleep(1); let b = a.buttons.matching(NSPredicate(format: "label IN {'Выйти','Log out','Sign out'}")); b.allElementsBoundByIndex.last { $0.isHittable }?.tap(); XCTAssertTrue(a.textFields["login-email"].waitForExistence(timeout: 8)) }
    func testL0English() { _ = setLook("LIGHT", "en") }
    func testL1() { _ = enter(); tour1("светлая en") }
    func testL2() { _ = enter(); tour2("светлая en") }
    func testL3() { _ = enter(); tour3("светлая en") }
    func testL9Back() { let a = app(); if a.buttons["discard"].exists { a.buttons["discard"].tap(); sleep(1); a.sheets.buttons.firstMatch.tap(); sleep(2) }; _ = setLook("DARK", "ru") }
}
