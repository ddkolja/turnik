import XCTest

/// T-67: сделанную тренировку можно изменить целиком, неотправленную — посмотреть, отправить и удалить, поездка из «Здоровья» попадает в дневник.
extension Audit {
    private func put(_ a: XCUIApplication, _ id: String, _ v: String) {
        let f = a.textFields[id]; _ = f.waitForExistence(timeout: 6); reveal(a, f); f.tap(); sleep(1)
        let old = f.value as? String ?? ""
        f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + v + "\n"); sleep(1)   // Enter убирает клавиатуру: по ней экран не листается
    }
    private func value(_ a: XCUIApplication, _ id: String) -> String { let f = a.textFields[id]; reveal(a, f); return f.value as? String ?? "" }

    /// Системное окно доступа к «Здоровью»: включить всё и разрешить; в iOS 27 ещё выбор срока.
    func allowHealth(_ a: XCUIApplication, wait: TimeInterval = 8) {
        let head = a.navigationBars["Доступ"]; guard head.waitForExistence(timeout: wait) else { return }
        let all = a.cells["UIA.Health.AuthSheet.AllCategoryButton"].firstMatch
        if all.exists, !a.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Отменить выбор'")).firstMatch.exists { all.tap(); sleep(1) }
        for step in 0..<3 {
            let go = a.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Продолжить','Разрешить'}")).firstMatch
            for _ in 0..<4 where go.exists && !go.isHittable { a.swipeUp(); usleep(600_000) }
            dump(a, "allow\(step)"); guard go.exists else { return }
            for y in [0.52, 0.56, 0.60, 0.64] where go.exists && !go.isEnabled { a.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: y)).tap(); sleep(1) }   // срок доступа
            if go.exists, go.isEnabled { go.tap(); sleep(2) }
            if !a.navigationBars["Доступ"].exists && !a.buttons["Разрешить"].exists { return }
        }
    }

    func testT67Edit() {
        continueAfterFailure = true
        var a = enter(); allowHealth(a); a.buttons["tab-diary"].firstMatch.tap(); sleep(3)
        let rows = by(a, "history-open-"); guard rows.firstMatch.waitForExistence(timeout: 8) else { note("правка", nil, "нет записей"); return }
        let id = rows.firstMatch.identifier; rows.firstMatch.tap(); sleep(2); a.buttons["session-edit"].tap(); sleep(5)
        let k0 = Int(value(a, "se-kcal")) ?? 0
        put(a, "se-reps-0", "100 100"); let k1 = Int(value(a, "se-kcal")) ?? 0
        note("калории вверх", k1 > k0, "\(k0) → \(k1)")
        put(a, "se-reps-0", "1"); let k2 = Int(value(a, "se-kcal")) ?? 0
        note("калории вниз", k2 < k1, "\(k1) → \(k2)")
        // добавить
        put(a, "se-add-reps", "12 11"); let add = a.buttons["se-add"]; reveal(a, add); add.tap(); sleep(2)
        let s = a.searchFields.firstMatch; _ = s.waitForExistence(timeout: 4); s.tap(); s.typeText("планка"); sleep(1)
        let e = by(a, "se-ex-").firstMatch; let name = e.label; e.tap(); sleep(2)
        let n = a.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'se-reps-'")).count
        note("добавлено", a.staticTexts.matching(NSPredicate(format: "label ==[c] %@", name)).firstMatch.exists || n > 0, "«\(name)», полей на экране \(n)")
        // порядок
        let down = a.buttons["se-down-0"]; reveal(a, down); down.tap(); sleep(1)
        note("порядок", value(a, "se-reps-1") == "1", "вторым стало «\(value(a, "se-reps-1"))»")
        // замена
        let rep = a.buttons["se-replace-0"]; reveal(a, rep); rep.tap(); sleep(2)
        let e2 = by(a, "se-ex-").firstMatch; _ = e2.waitForExistence(timeout: 4); let name2 = e2.label; e2.tap(); sleep(2)
        let k3 = value(a, "se-kcal"); a.buttons["se-save"].tap(); sleep(4)
        note("сохранилось", !a.buttons["se-save"].exists, any(a, "se-error").exists ? any(a, "se-error").label : "")
        a = relaunch(); a.buttons["tab-diary"].firstMatch.tap(); sleep(3); let r = a.buttons[id]; _ = r.waitForExistence(timeout: 8); r.tap(); sleep(2)
        let t = texts(a)
        note("после перезапуска", t.contains(name2) && any(a, "session-kcal").label.contains(k3), "замена «\(name2)», ккал \(k3): \(any(a, "session-kcal").label)")
        note("фото и лента", reveal(a, a.buttons["publish-photo"]), "кнопка в записи")
    }

    /// Перед прогоном скрипт кладёт в outbox/failed две записи: целую «QA целая» и битую «QA битая».
    func testT67Unsent() {
        continueAfterFailure = true
        let a = enter(); allowHealth(a); let open = a.buttons["unsent-open"]; guard open.waitForExistence(timeout: 10) else { dump(a, "unsent"); note("полоса", false, "нет"); return }
        note("полоса", open.label.contains("2"), open.label); open.tap(); sleep(2); dump(a, "unsent")
        let t = texts(a); note("видно, что внутри", t.contains("QA целая") && t.contains("QA битая") && t.contains("Подтягивания") && t.contains("10 · 8"), "")
        func row(_ n: String, _ b: String) -> XCUIElement {
            let y = a.staticTexts[n].frame.midY
            return a.buttons.matching(identifier: b).allElementsBoundByIndex.filter { $0.frame.midY > y }.min { $0.frame.midY < $1.frame.midY } ?? a.buttons[b].firstMatch
        }
        row("QA битая", "unsent-send").tap(); sleep(4); note("битая не ушла", a.staticTexts["QA битая"].exists && texts(a).contains("Сервер отказал"), "")
        row("QA битая", "unsent-delete").tap(); sleep(1); let ok = a.buttons["unsent-delete-ok"].firstMatch; note("спросил", ok.exists, ""); ok.tap(); sleep(2)
        note("удалена", !a.staticTexts["QA битая"].exists, "")
        row("QA целая", "unsent-send").tap(); sleep(5); note("отправлена", any(a, "unsent-empty").exists, "")
        a.buttons["unsent-close"].tap(); sleep(1); note("полосы нет", !a.buttons["unsent-open"].exists, "")
        a.buttons["tab-diary"].firstMatch.tap(); sleep(3); note("в дневнике", texts(a).contains("QA целая"), "")
    }

    /// Тренировка заносится в «Здоровье» руками, приложение должно само показать её в дневнике.
    func testT67Health() {
        continueAfterFailure = true
        let w = XCUIApplication(bundleIdentifier: "net.dieza.turniksim.ridewriter"); w.launch(); allowHealth(w)
        let st = w.staticTexts["ride-state"]; for _ in 0..<10 where st.label == "…" { sleep(1) }
        guard st.label == "записано" else { dump(w, "ride_writer"); note("поездка записана в «Здоровье»", nil, st.label); return }
        let a = enter(); allowHealth(a); dump(a, "ride_app"); a.buttons["tab-profile"].tap(); sleep(4); dump(a, "ride_profile"); let r = a.buttons["integration-health"]; reveal(a, r); r.tap(); sleep(4)
        for _ in 0..<2 { allowHealth(a, wait: 40) }   // второй лист (тренировки) на загруженной машине идёт долго
        sleep(10); a.buttons["tab-diary"].firstMatch.tap(); sleep(5); dump(a, "ride_diary")
        note("поездка в дневнике", texts(a).contains("Велосипед"), String(texts(a).prefix(900)))
        XCTAssertTrue(texts(a).contains("Велосипед"), "поездка из «Здоровья» не появилась в дневнике")
    }
}

extension Audit {
    /// До первого замера — последний пульс из «Здоровья» (150 в поездке RideWriter), прочерка нет.
    func testT67Pulse() {
        continueAfterFailure = true
        let a = enter(); allowHealth(a); card(a); a.buttons["card-start"].tap(); sleep(9); dump(a, "pulse")
        let hr = any(a, "vitals-hr"); note("пульс сразу числом", hr.exists && hr.label.contains("150"), hr.exists ? hr.label : "строки нет")
        quit(a)
    }
}
