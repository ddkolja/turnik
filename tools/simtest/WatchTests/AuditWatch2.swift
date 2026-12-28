import XCTest

/// Кнопки часов, которых не касался ни один прогон: профиль, звук, карточка, программы, практики, лента.
@MainActor
final class AuditWatch2: XCTestCase {
    func note(_ id: String, _ ok: Bool?, _ t: String) { print("AUDIT|\(id)|\(ok == nil ? "не проверено" : ok! ? "работает" : "сломано")|\(t)") }
    func open(_ section: Int) -> XCUIApplication {
        let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launchArguments = ["-section", "\(section)"]; a.launch(); sleep(4)
        // Прошлая проверка могла оставить итог или идущую тренировку.
        if a.buttons["pause"].exists { a.buttons["pause"].tap(); sleep(2) }
        if a.buttons["finish"].exists { a.buttons["finish"].tap(); sleep(3) }
        let done = a.buttons.matching(NSPredicate(format: "identifier == 'done' OR label == 'Готово'")).firstMatch
        if done.exists || a.staticTexts["ГОТОВО"].exists { for _ in 0..<8 where !(done.exists && done.isHittable) { a.swipeUp(); sleep(1) }; if done.exists { done.tap(); sleep(3) }; a.terminate(); a.launch(); sleep(4) }
        save(a, "open_\(section)"); return a
    }
    func save(_ a: XCUIApplication, _ n: String) { try? a.debugDescription.write(toFile: "/tmp/audit_w_\(n).txt", atomically: true, encoding: .utf8) }
    /// Колёсико в эмуляторе срабатывает раз в несколько секунд, поэтому тянем пальцем на четверть экрана.
    func show(_ a: XCUIApplication, _ e: XCUIElement) -> Bool {
        for _ in 0..<20 { if e.exists, e.isHittable, e.frame.midY > 40, e.frame.midY < a.frame.height - 20 { return true }
            let back = e.exists && e.frame.midY <= 40
            a.coordinate(withNormalizedOffset: .init(dx: 0.04, dy: back ? 0.45 : 0.7)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.04, dy: back ? 0.7 : 0.45))); usleep(600_000) }
        return e.exists && e.isHittable
    }
    func flip(_ a: XCUIApplication, _ l: String) {
        let s = a.switches.matching(NSPredicate(format: "label == %@ OR identifier == %@", l, l)).firstMatch
        guard show(a, s) else { note("часы-\(l)", nil, "не найден"); return }
        let b = "\(s.value ?? "")"; s.tap(); sleep(1); let c = "\(s.value ?? "")"; s.tap(); sleep(1); note("часы-\(l)", b != c, "\(b) → \(c) → \(s.value ?? "")")
    }
    func testProfileSound() {
        continueAfterFailure = true
        let a = open(5); save(a, "profile"); 
        func week() -> XCUIElement { a.cells.matching(NSPredicate(format: "label BEGINSWITH 'В неделю'")).firstMatch }
        if show(a, week()) { let b = week().label; week().buttons.matching(NSPredicate(format: "identifier == 'minus' OR label == 'Удалить'")).firstMatch.tap(); sleep(2); let m = week().label; week().buttons.matching(NSPredicate(format: "identifier == 'plus' OR label == 'Добавить'")).firstMatch.tap(); sleep(2); note("часы-В неделю", m != b && week().label == b, "\(b) → \(m) → \(week().label)") } else { save(a, "profile2"); note("часы-В неделю", nil, "не найден") }
        flip(a, "watch-art")
        let q = a.buttons["Тишина на тренировке"]; if q.exists || show(a, q) { q.tap(); sleep(1); note("часы-Тишина", a.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Фокусирование'")).firstMatch.exists, "объяснение открылось") }
        let b = open(5); let z = b.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Звук'")).firstMatch; guard show(b, z) else { note("часы-Звук", nil, "не найден"); return }
        z.tap(); sleep(1); save(b, "sound"); note("часы-Звук", b.switches.count > 0, "переключателей \(b.switches.count)"); for l in ["Звук в тренировке", "Сигналы отсчёта", "Вибрация"] { flip(b, l) }
        let t = b.buttons["snd-test"]; if show(b, t) { t.tap(); sleep(1); note("часы-snd-test", b.staticTexts["snd-status"].exists, b.staticTexts["snd-status"].exists ? b.staticTexts["snd-status"].label : "ответа нет") }
    }
    func testCard2() {
        continueAfterFailure = true
        let a = open(0); save(a, "library"); let r = a.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-'")).firstMatch; guard show(a, r) else { save(a, "library2"); note("часы-каталог", nil, "строк нет"); return }
        r.tap(); sleep(3); save(a, "card"); a.swipeUp(); sleep(1); a.swipeUp(); sleep(1); flip(a, "watch-warm"); flip(a, "watch-cool")
        let f = a.buttons["watch-fav"]; if show(a, f) { let b = f.label; f.tap(); sleep(2); note("часы-watch-fav", f.label != b, "\(b) → \(f.label)"); f.tap(); sleep(1) }
    }
    func testOther() { continueAfterFailure = true; for (n, s) in [(1, "exercises"), (2, "diary"), (3, "feed"), (4, "progress")] { let a = open(n); save(a, s); note("часы-раздел \(s)", !a.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'не удалось' OR label CONTAINS[c] 'error'")).firstMatch.exists, a.staticTexts.allElementsBoundByIndex.prefix(6).map(\.label).joined(separator: " · ")) } }
}

/// Остаток аудита (T-54): элементы часов, которых не нажимал ни один прогон.
extension AuditWatch2 {
    private func words(_ a: XCUIApplication) -> String { a.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).joined(separator: " · ") }
    private func tapText(_ a: XCUIApplication, _ t: String) -> Bool {
        let e = a.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", t)).firstMatch
        guard show(a, e) else { note("часы-\(t)", nil, "не найдено: \(words(a).prefix(120))"); return false }
        e.tap(); sleep(3); return true
    }
    private func pull(_ a: XCUIApplication) { for _ in 0..<4 { a.swipeDown() }; a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95))); sleep(3) }
    private func typeIn(_ a: XCUIApplication, _ field: XCUIElement, _ text: String, _ id: String) {
        guard show(a, field) else { note("часы-\(id)", nil, "поле не найдено"); return }
        field.tap(); sleep(2); a.typeText(text); sleep(1)
        let ok = a.buttons.allElementsBoundByIndex.first { $0.frame.minY < 30 && $0.frame.minX > 90 }
        guard let ok else { save(a, "input_\(id)"); note("часы-\(id)", nil, "ввод не открылся"); return }
        note("часы-ввод \(id)", nil, "подтверждаем кнопкой «\(ok.label)»"); ok.tap(); sleep(3); save(a, "typed_\(id)")
    }
    private func demo(_ kind: String) -> XCUIApplication { let a = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp"); a.terminate(); a.launchEnvironment["TURNIK_DEMO"] = kind; a.launch(); sleep(4); return a }

    func testG1Library() {
        continueAfterFailure = true
        let a = open(0); save(a, "g_library")
        let p = a.buttons["watch-section"].exists ? a.buttons["watch-section"] : a.descendants(matching: .any)["watch-section"].firstMatch
        if show(a, p) { p.tap(); sleep(2); if tapText(a, "Избранное") { note("часы-watch-section", a.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Избранное'")).count > 0, words(a)) } } else { note("часы-watch-section", nil, "не найден") }
        let b = open(0); pull(b); note("часы-каталог: обновить", b.buttons.count > 0 && !b.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'не удалось'")).firstMatch.exists, words(b))
        let s = b.searchFields.firstMatch.exists ? b.searchFields.firstMatch : b.textFields.firstMatch
        typeIn(b, s, "Жим", "поиск тренировок"); let r = b.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'watch-workout-' AND label BEGINSWITH 'Жим'")).firstMatch
        note("часы-поиск тренировок", show(b, r), r.exists ? r.label : "строки «Жим» нет")
    }
    func testG2Exercises() {
        continueAfterFailure = true
        let a = open(1); pull(a); note("часы-упражнения: обновить", !words(a).isEmpty, words(a))
        let s = a.searchFields.firstMatch.exists ? a.searchFields.firstMatch : a.textFields.firstMatch
        typeIn(a, s, "Алмаз", "поиск упражнений"); note("часы-поиск упражнений", a.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Алмаз'")).count > 0, words(a))
    }
    func testG3Feed() {
        continueAfterFailure = true
        let a = open(3); save(a, "g_feed")
        let like = a.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'heart' OR label CONTAINS 'ердц' OR label CONTAINS 'нравится' OR label MATCHES '[0-9]+'")).firstMatch
        if show(a, like) { let b = like.label + "\(like.value ?? "")"; like.tap(); sleep(2); note("часы-лента: нравится", like.label + "\(like.value ?? "")" != b, "\(b) → \(like.label)"); like.tap(); sleep(1) } else { note("часы-лента: нравится", nil, "кнопки нет") }
        let b = open(3); let pick = b.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Лента'")).firstMatch
        if show(b, pick) { pick.tap(); sleep(2); if tapText(b, "Друзья") { note("часы-лента: раздел", b.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Друзья' OR label CONTAINS 'Пока пусто'")).count > 0, words(b)) } } else { note("часы-лента: раздел", nil, "не найден") }
        let c = open(3); let text = "Часы \(Int(Date().timeIntervalSince1970) % 100000)"
        typeIn(c, c.textFields.firstMatch, text, "новая запись"); sleep(3); note("часы-новая запись", c.staticTexts[text].exists, text)
    }
    func testG4Profile() {
        continueAfterFailure = true
        var a = open(5); let lang = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Язык'")).firstMatch
        if show(a, lang) { lang.tap(); sleep(2); if tapText(a, "English") { a = open(5); let en = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Language'")).firstMatch; note("часы-Язык", show(a, en), words(a)); if en.exists { en.tap(); sleep(2); _ = tapText(a, "Русский") } } } else { note("часы-Язык", nil, "не найден") }
        a = open(5); if tapText(a, "Звук") { let s = a.sliders.firstMatch; if show(a, s) { let b = "\(s.value ?? "")"; let m = s.buttons.firstMatch; if m.exists { m.tap() } else { s.coordinate(withNormalizedOffset: .init(dx: 0.1, dy: 0.5)).tap() }; sleep(1); note("часы-громкость", "\(s.value ?? "")" != b, "\(b) → \(s.value ?? "")") } else { note("часы-громкость", nil, "ползунка нет") } }
    }
    func testG5Programs() {
        continueAfterFailure = true
        let a = open(0); guard tapText(a, "Программы") else { return }; save(a, "g_programs")
        let row = a.buttons.element(boundBy: a.buttons.count > 1 ? 1 : 0); if show(a, row) { row.tap(); sleep(3) }; save(a, "g_program")
        let start = a.buttons.matching(NSPredicate(format: "label == 'Начать программу'")).firstMatch
        if show(a, start) { start.tap(); sleep(3); let leave = a.buttons["Покинуть программу"]; note("часы-Начать программу", leave.exists, words(a)) } else { note("часы-Начать программу", nil, "кнопки нет: \(words(a).prefix(120))") }
        let day = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'День'")).firstMatch
        if show(a, day) { day.tap(); sleep(3); note("часы-День программы", !a.buttons["Покинуть программу"].exists, words(a)) } else { note("часы-День программы", nil, "нет") }
        let b = open(0); if tapText(b, "Программы") { let r = b.buttons.element(boundBy: b.buttons.count > 1 ? 1 : 0); if show(b, r) { r.tap(); sleep(3) }; let l = b.buttons["Покинуть программу"]; if show(b, l) { l.tap(); sleep(2); let ok = b.buttons["prog-leave-ok"]; if ok.exists { ok.tap(); sleep(3) } } }
    }
    func testG6Links() {
        continueAfterFailure = true
        let a = open(0); if tapText(a, "Сообщество") { save(a, "g_comm"); let r = a.buttons.matching(NSPredicate(format: "label CONTAINS 'мин'")).firstMatch; if show(a, r) { let t = r.label; r.tap(); sleep(3); note("часы-тренировка сообщества", !a.buttons[t].exists, words(a)) } else { note("часы-тренировка сообщества", nil, "пусто: \(words(a).prefix(100))") } }
        let b = open(0); if tapText(b, "Разминки") { note("часы-Разминки", b.buttons.matching(NSPredicate(format: "label == 'Растяжка' OR label == 'Разминка' OR label == 'Утренняя гимнастика'")).count > 0, words(b))
            if tapText(b, "Утренняя гимнастика") { save(b, "g_routines"); let r = b.buttons.matching(NSPredicate(format: "label CONTAINS 'мин'")).firstMatch; if show(b, r) { r.tap(); sleep(8); save(b, "g_started"); note("часы-начать разминку", !r.exists, words(b)) } else { note("часы-начать разминку", nil, words(b)) } } }
    }
    func testG7Player() {
        continueAfterFailure = true
        var a = demo("work"); func val(_ id: String) -> String { let e = a.descendants(matching: .any)[id].firstMatch; return e.exists ? e.label : "?" }
        var v = val("reps"); a.buttons["reps-minus"].tap(); sleep(1); note("часы-reps-minus", val("reps") != v, "\(v) → \(val("reps"))")
        a.buttons["reps"].tap(); sleep(1); v = val("reps"); XCUIDevice.shared.rotateDigitalCrown(delta: 1.5); sleep(2); note("часы-колёсико повторов", val("reps") != v, "\(v) → \(val("reps"))")
        let d = a.buttons["reps-done"]; if d.exists { d.tap(); sleep(1); note("часы-reps-done", !d.exists, "") } else { note("часы-reps-done", nil, "нет") }
        a = demo("rest"); save(a, "g_rest")
        for id in ["prep-plus", "prep-minus"] { let b = a.buttons[id]; if b.exists { v = val("prep-value"); b.tap(); sleep(1); note("часы-\(id)", val("prep-value") != v, "\(v) → \(val("prep-value"))") } else { note("часы-\(id)", nil, "нет") } }
        for k in ["sides", "restsides", "sets", "setsrest", "time", "pause"] { a = demo(k); save(a, "g_\(k)"); note("часы-экран \(k)", nil, a.buttons.allElementsBoundByIndex.map { "\($0.identifier)/\($0.label)" }.joined(separator: ", ")) }
    }
}

extension AuditWatch2 {
    /// Низ профиля: колёсико там забирает счётчик «В неделю», поэтому листаем смахиванием.
    func testG8ProfileBottom() {
        continueAfterFailure = true
        let app = "net.dieza.turnik2.watchkitapp"
        func bottom(_ prefix: String) -> (XCUIApplication, XCUIElement) {
            let a = open(5); let e = a.descendants(matching: .any).matching(NSPredicate(format: "(elementType == 9 OR elementType == 40) AND label BEGINSWITH %@", prefix)).firstMatch
            for _ in 0..<8 where !(e.exists && e.isHittable && e.frame.midY > 40 && e.frame.midY < a.frame.height - 20) { a.swipeUp(); sleep(1) }
            save(a, "g8"); return (a, e)
        }
        let (a, art) = bottom("Картинки техники")
        if art.exists { let v = a.switches["watch-art"]; let b = "\(v.value ?? "")"; v.tap(); sleep(1); note("часы-watch-art", "\(v.value ?? "")" != b, "\(b) → \(v.value ?? "")"); v.tap(); sleep(1) } else { note("часы-watch-art", nil, "не найден в \(app)") }
        let (q, quiet) = bottom("Тишина на тренировке"); if quiet.exists { quiet.tap(); sleep(2); note("часы-Тишина", q.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Фокусирование'")).firstMatch.exists, "объяснение открылось") } else { note("часы-Тишина", nil, "не найдено") }
        let (s, sound) = bottom("Звук"); guard sound.exists else { note("часы-Звук", nil, "не найден"); return }
        sound.tap(); sleep(2); note("часы-Звук", s.switches.count > 0, "переключателей \(s.switches.count)")
        for l in ["Звук в тренировке", "Сигналы отсчёта", "Вибрация"] { let w = s.switches.matching(NSPredicate(format: "label == %@", l)).firstMatch; for _ in 0..<4 where !(w.exists && w.isHittable) { s.swipeUp(); sleep(1) }
            if w.exists { let b = "\(w.value ?? "")"; w.tap(); sleep(1); let c = "\(w.value ?? "")"; w.tap(); sleep(1); note("часы-\(l)", b != c, "\(b) → \(c)") } else { note("часы-\(l)", nil, "не найден") } }
        let sl = s.sliders.firstMatch; for _ in 0..<5 where !(sl.exists && sl.isHittable) { s.swipeUp(); sleep(1) }
        if sl.exists { save(s, "g8_slider"); let b = "\(sl.value ?? "")"; sl.coordinate(withNormalizedOffset: .init(dx: 0.1, dy: 0.5)).tap(); sleep(1); note("часы-громкость", "\(sl.value ?? "")" != b, "\(b) → \(sl.value ?? "")") } else { note("часы-громкость", nil, "ползунка нет") }
        let t = s.buttons["snd-test"]; for _ in 0..<4 where !(t.exists && t.isHittable) { s.swipeUp(); sleep(1) }
        if t.exists { t.tap(); sleep(2); note("часы-snd-test", s.staticTexts["snd-status"].exists, s.staticTexts["snd-status"].exists ? s.staticTexts["snd-status"].label : "ответа нет") } else { note("часы-snd-test", nil, "нет") }
    }
}

extension AuditWatch2 {
    func testG9Volume() {
        continueAfterFailure = true
        let a = open(5); let z = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Звук'")).firstMatch
        for _ in 0..<8 where !(z.exists && z.isHittable && z.frame.midY > 40 && z.frame.midY < a.frame.height - 20) { a.swipeUp(); sleep(1) }
        z.tap(); sleep(2); let sl = a.sliders.firstMatch
        for _ in 0..<12 where !(sl.exists && sl.frame.midY > 40 && sl.frame.midY < a.frame.height - 20) { let back = sl.exists && sl.frame.midY <= 40; a.coordinate(withNormalizedOffset: .init(dx: 0.04, dy: back ? 0.45 : 0.65)).press(forDuration: 0.05, thenDragTo: a.coordinate(withNormalizedOffset: .init(dx: 0.04, dy: back ? 0.6 : 0.5))); sleep(1) }
        guard sl.exists else { note("часы-громкость", nil, "ползунок не на экране: \(sl.exists ? "\(sl.frame)" : "нет")"); return }
        let b = "\(sl.value ?? "")"; sl.coordinate(withNormalizedOffset: .init(dx: 0.08, dy: 0.5)).tap(); sleep(1); let c = "\(sl.value ?? "")"
        sl.coordinate(withNormalizedOffset: .init(dx: 0.92, dy: 0.5)).tap(); sleep(1); note("часы-громкость", c != b, "\(b) → \(c) → \(sl.value ?? ""), рамка \(sl.frame)")
    }
}
