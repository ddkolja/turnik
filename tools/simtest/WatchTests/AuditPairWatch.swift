import XCTest

@MainActor
final class AuditPairWatch: XCTestCase {
    func say(_ n: Int, _ t: String) { try? t.write(toFile: "/tmp/pair_\(n)", atomically: true, encoding: .utf8) }
    func hear(_ n: Int, _ s: Int = 120) -> String { for _ in 0..<s { if let t = try? String(contentsOfFile: "/tmp/pair_\(n)", encoding: .utf8) { return t }; sleep(1) }; return "нет ответа" }
    func note(_ id: String, _ ok: Bool?, _ t: String) { print("AUDIT|\(id)|\(ok == nil ? "не проверено" : ok! ? "работает" : "сломано")|\(t)") }
    func any(_ a: XCUIApplication, _ i: String) -> XCUIElement { a.descendants(matching: .any)[i].firstMatch }
    /// Системные запросы (уведомления, «Здоровье») висят поверх приложения и перехватывают нажатия.
    func clearPrompts() {
        let c = XCUIApplication(bundleIdentifier: "com.apple.Carousel")
        for _ in 0..<6 where c.alerts.firstMatch.exists { let b = c.buttons.matching(NSPredicate(format: "label IN {'Разрешить','OK','ОК','Allow'}")).firstMatch
            if b.exists, b.isHittable { b.tap() } else { XCUIDevice.shared.rotateDigitalCrown(delta: 2) }; sleep(2) }
        print("AUTH окно поверх: \(c.alerts.firstMatch.exists) \(c.buttons.allElementsBoundByIndex.map(\.label))")
    }
    func see(_ a: XCUIApplication) -> String { a.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label).joined(separator: " · ") }
    func testWatch() {
        continueAfterFailure = true
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); let p1 = hear(1, 200); a.activate(); sleep(3)
        let st = any(a, "step"), r = any(a, "reps"); _ = st.waitForExistence(timeout: 15)
        note("9-телефон → часы: старт", st.exists && p1.lowercased().hasPrefix(st.label.lowercased()), "телефон: \(p1); часы: \(st.exists ? st.label : "нет упражнения") \(r.exists ? r.label : "-"); \(see(a))")
        if a.buttons["reps-plus"].exists { a.buttons["reps-plus"].tap(); sleep(1) }; let v = r.exists ? r.label : "-"; if a.buttons["next"].exists { a.buttons["next"].tap() }; sleep(1); say(2, "нажал «сделал» с \(v)")
        let p3 = hear(3); sleep(2); note("А5-число с телефона на часах", r.exists && p3.hasSuffix("|" + r.label), "телефон: \(p3); часы: \(st.exists ? st.label : "-") \(r.exists ? r.label : "-")")
        if a.buttons["pause"].exists { a.buttons["pause"].tap() }; sleep(2); say(4, "пауза на часах=\(a.buttons["resume"].exists)")
        let p5 = hear(5); sleep(2); note("А16-правка плана с телефона на часах", st.exists && st.label.lowercased() == p5.lowercased(), "телефон: \(p5); часы: \(st.exists ? st.label : "-")")
        if a.buttons["pause"].exists { a.buttons["pause"].tap(); sleep(2) }; let f = a.buttons["finish"]; if f.exists { f.tap(); sleep(1); let c = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Завершить'")).allElementsBoundByIndex.last; c?.tap() }; sleep(4); say(6, "«Завершить» нажато=\(f.exists), итог на часах=\(a.buttons["done"].exists)"); note("Д7-итог часов", a.buttons["done"].exists, see(a))
        _ = hear(7); sleep(4); say(8, a.buttons["done"].exists ? "итог на часах ещё висит" : "итог на часах закрыт")
    }

    /// Вес: телефон начал, часы меняют вес, телефон меняет вес, часы отмечают подход и завершают.
    func testWatchWeight() {
        continueAfterFailure = true
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate(); let p = hear(60, 200); a.activate(); sleep(3)
        let w = a.buttons["weight"].firstMatch; guard w.waitForExistence(timeout: 45) else { note("вес на часах", false, "телефон: \(p); \(see(a))"); say(61, "нет"); return }
        note("вес на часах тот же, что на телефоне", w.label == p, "телефон: \(p); часы: \(w.label)")
        w.tap(); sleep(1); for _ in 0..<3 { a.buttons["weight-plus"].tap(); usleep(300_000) }; let v = any(a, "weight-value").label; a.buttons["weight-done"].tap(); sleep(1)
        note("вес поправлен на часах", w.label == v && v != p, "\(p) → \(w.label)"); say(61, w.label)
        let q = hear(62); sleep(2); note("вес с телефона на часах", w.label == q, "телефон: \(q); часы: \(w.label)")
        for _ in 0..<5 { a.buttons["reps-plus"].tap(); usleep(200_000) }; a.buttons["next"].tap(); sleep(2); say(63, "подход отмечен на часах с весом \(q)")
        _ = hear(64); a.buttons["pause"].tap(); sleep(2); let f = a.buttons["finish"]; if f.exists { f.tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Завершить'")).allElementsBoundByIndex.last?.tap() }; sleep(3); say(65, "завершено")
        sleep(8); if a.buttons["done"].exists { a.buttons["done"].tap() }
    }

    /// Что часы показывают в каждом формате; тренировку запускает телефон (AuditPair.testPhoneFormats).
    func testWatchFormats() {
        continueAfterFailure = true
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.activate()
        for i in 0..<7 { let f = hear(20 + i, 200); a.activate(); sleep(4); let st = any(a, "step"); note("часы-формат \(f)", st.exists, see(a) + " | кнопки: " + a.buttons.allElementsBoundByIndex.map(\.identifier).joined(separator: ",")); say(40 + i, "видел") }
    }
    func scrollTo(_ a: XCUIApplication, _ e: XCUIElement, _ n: Int = 14) -> Bool { for _ in 0..<n where !(e.exists && e.isHittable) { XCUIDevice.shared.rotateDigitalCrown(delta: 0.35); usleep(500_000) }; return e.exists && e.isHittable }
    /// 10: только часы — список, карточка, старт, «сделал», завершить, запись дошла.
    func testAlone() {
        continueAfterFailure = true
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launch(); sleep(5); clearPrompts()
        let all = a.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")); var row = all.firstMatch
        for _ in 0..<10 { if let x = all.allElementsBoundByIndex.first(where: { $0.isHittable }) { row = x; break }; XCUIDevice.shared.rotateDigitalCrown(delta: 0.4); usleep(600_000) }
        guard row.exists, row.isHittable else { note("10-список на часах", false, see(a)); return }; note("10-список на часах", true, row.label); row.tap(); sleep(4)
        note("часы-карточка", nil, see(a) + " | " + a.buttons.allElementsBoundByIndex.map { "\($0.identifier)/\($0.label)" }.joined(separator: ", "))
        let f = a.buttons["watch-fav"]; if f.exists { let b = f.label; f.tap(); sleep(2); note("часы-избранное", f.label != b, "\(b) → \(f.label)"); f.tap(); sleep(1) }
        let w = a.switches["watch-warm"]; if scrollTo(a, w, 8) { let b = "\(w.value ?? "")"; w.coordinate(withNormalizedOffset: .init(dx: 0.85, dy: 0.5)).tap(); sleep(1); note("часы-разминка переключается", "\(w.value ?? "")" != b, "\(b) → \(w.value ?? "")") }
        let s = a.buttons["watch-start"]; for _ in 0..<8 where !(s.exists && s.isHittable) { XCUIDevice.shared.rotateDigitalCrown(delta: -1); usleep(500_000) }; guard s.exists else { note("10-старт с часов", nil, "кнопки нет: \(see(a))"); return }; s.tap(); sleep(8); note("10-старт с часов", any(a, "step").exists, see(a))
        for _ in 0..<4 where a.buttons["next"].exists { a.buttons["next"].tap(); sleep(2) }; note("10-ход", any(a, "step").exists, see(a))
        a.buttons["pause"].tap(); sleep(2); a.buttons["finish"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Завершить'")).allElementsBoundByIndex.last?.tap(); sleep(6)
        note("10-итог на часах", a.buttons["done"].exists, see(a)); if a.buttons["done"].exists { scrollTo(a, a.buttons["done"], 4); a.buttons["done"].tap() }; sleep(3); note("10-«Готово»", !a.buttons["done"].exists, see(a))
    }
    /// Разделы каталога, лента, профиль: открывается ли и есть ли выход.
    func testSections() {
        continueAfterFailure = true
        for id in ["watch-nav-programs", "watch-nav-routines", "watch-nav-complexes", "watch-nav-users"] {
            let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launch(); sleep(4); let b = any(a, id)
            guard scrollTo(a, b, 5) else { note("часы-\(id)", nil, "не найден"); continue }; b.tap(); sleep(3); let first = see(a), back = a.buttons["BackButton"].exists; let r = a.cells.firstMatch; var inner = ""; if id != "watch-nav-steps", r.exists, r.isHittable { r.tap(); sleep(3); inner = see(a) }
            note("часы-\(id)", back && !first.hasPrefix("Turnik"), "\(first.prefix(120)) → \(inner.prefix(160))")
        }
        for (n, name) in [(1, "Упражнения"), (3, "Лента"), (5, "Профиль")] { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launchArguments = ["-section", "\(n)"]; a.launch(); sleep(5)
            if n == 5 { for t in ["Звук", "Тишина"] { let r = a.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t)).firstMatch; if scrollTo(a, r, 8) { r.tap(); sleep(2); note("часы-профиль \(t)", a.buttons["BackButton"].exists, see(a)); if a.buttons["BackButton"].exists { a.buttons["BackButton"].tap(); sleep(1) } } else { note("часы-профиль \(t)", nil, "не найден") } } }
            else { let r = a.cells.buttons.element(boundBy: n == 3 ? 1 : 0); let was = see(a); if r.exists { r.tap(); sleep(2) }; note("часы-\(name)", !was.isEmpty, "\(was.prefix(150)) → \(see(a).prefix(150))") } }
    }

    func testCardOptions() {
        continueAfterFailure = true
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launch(); sleep(5); clearPrompts()
        let all = a.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'"))
        for _ in 0..<10 { if let x = all.allElementsBoundByIndex.first(where: { $0.isHittable }) { x.tap(); break }; XCUIDevice.shared.rotateDigitalCrown(delta: 0.4); usleep(600_000) }
        sleep(4); for _ in 0..<3 where !a.switches["watch-warm"].isHittable { XCUIDevice.shared.rotateDigitalCrown(delta: 1); sleep(1); if !a.switches["watch-warm"].isHittable { a.swipeLeft(); sleep(1) } }
        for id in ["watch-warm", "watch-cool"] { let w = a.switches[id]; guard w.exists else { note("часы-\(id)", nil, "не найден: \(see(a))"); continue }
            let k = w.switches.firstMatch; print("AUTH \(id) \(w.frame) hit \(w.isHittable) внутри \(k.exists ? "\(k.frame)" : "-")"); let b = "\(w.value ?? "")"; w.tap(); sleep(2); let c = "\(w.value ?? "")"; note("часы-\(id)", b != c, "\(b) → \(c)") }
        let f = a.buttons["watch-fav"]; if f.exists { if !f.isHittable { XCUIDevice.shared.rotateDigitalCrown(delta: 0.5); sleep(1) }; let b = f.label; f.tap(); sleep(2); note("часы-избранное", f.label != b, "\(b) → \(f.label)"); f.tap(); sleep(1) } else { note("часы-избранное", nil, a.buttons.allElementsBoundByIndex.map(\.identifier).joined(separator: ",")) }
    }

    /// Начал на часах, приложение часов перезапустилось посреди тренировки: должно остаться то же упражнение той же тренировки.
    /// Условие: до этого с телефона запускали ДРУГУЮ тренировку (её план лежит в контексте телефона).
    func testWatchRelaunch() {
        continueAfterFailure = true
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launch(); sleep(5); clearPrompts()
        let all = a.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")); var name = ""
        for _ in 0..<10 { if let x = all.allElementsBoundByIndex.first(where: { $0.isHittable }) { name = x.label; x.tap(); break }; XCUIDevice.shared.rotateDigitalCrown(delta: 0.4); usleep(600_000) }
        let s = a.buttons["watch-start"]; guard s.waitForExistence(timeout: 8) else { note("8-часы перезапуск", nil, "нет «Старт»: \(see(a))"); return }; s.tap()
        guard any(a, "step").waitForExistence(timeout: 12) else { note("8-часы перезапуск", nil, "не началась: \(see(a))"); return }
        for _ in 0..<5 where a.buttons["next"].exists { a.buttons["next"].tap(); sleep(2) }
        let was = any(a, "step").label, wasAll = see(a); a.terminate(); sleep(2); a.launch(); sleep(6)
        let now = any(a, "step").exists ? any(a, "step").label : "нет упражнения"; note("8-часы перезапуск", now == was, "\(name): было «\(was)» (\(wasAll)), стало «\(now)» (\(see(a)))")
        if a.buttons["pause"].exists { a.buttons["pause"].tap(); sleep(2) }; if a.buttons["finish"].exists { a.buttons["finish"].tap(); sleep(1); a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Завершить'")).allElementsBoundByIndex.last?.tap(); sleep(6) }
        note("8-часы итог после перезапуска", nil, see(a)); if a.buttons["done"].exists { a.buttons["done"].tap(); sleep(2) }
        // Снова открыли в первую минуту после финиша: план из контекста телефона не должен подменить закрытую тренировку.
        a.terminate(); a.launch(); sleep(80); note("8-часы закрыл и открыл", nil, see(a))
    }
    /// 3 и 7 на часах: поиск упражнения по народному названию; объём «подходов», поставленный на телефоне, виден на карточке часов.
    /// Подписи одним снимком: список может перестроиться, пока элементы читаются по одному.
    func labels(_ a: XCUIApplication) -> [String] {
        a.debugDescription.split(separator: "\n").filter { $0.contains("StaticText") }.compactMap { l in l.range(of: "label: '").map { String(l[$0.upperBound...].dropLast()) } }
    }
    func testFixWatch() {
        continueAfterFailure = true
        func open(_ section: String) -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launchArguments = ["-section", section]; a.launch(); sleep(5); clearPrompts(); return a }
        func search(_ a: XCUIApplication, _ q: String) -> Bool {
            let f = a.textFields["Поиск"]; for _ in 0..<4 where !f.waitForExistence(timeout: 3) { a.swipeDown(); sleep(1) }
            guard f.exists else { return false }; f.tap(); sleep(3); a.typeText(q); sleep(2)
a.buttons["Поиск"].firstMatch.tap(); sleep(5); return true
        }
        var a = open("1"); if search(a, "отжимания ганибала") { let l = labels(a); note("сд7 часы", l.contains { $0.contains("Ганнибала") }, "\(l.prefix(12))") } else { note("сд7 часы", nil, "поле поиска не найдено: \(see(a))") }
        a = open("0"); guard search(a, "Дьявольский") else { note("сд3 часы", nil, "поле поиска не найдено: \(see(a))"); return }
        let row = a.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")).firstMatch; guard scrollTo(a, row, 6) else { note("сд3 часы", nil, "строка не найдена: \(see(a))"); return }
        note("сд3 список часов", nil, row.label); row.tap(); sleep(5); var t = labels(a)
        for _ in 0..<3 where !t.contains(where: { $0.contains("всего 300") }) { a.swipeUp(); sleep(1); t = labels(a) }   // план — на второй странице карточки
        note("сд3 часы", t.contains { $0.contains("300") }, "\(t.prefix(20))")
    }
}
