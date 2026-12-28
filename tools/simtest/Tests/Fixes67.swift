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

    /// Перед прогоном скрипт заводит запись «QA круги»: подтягивания 10·10·10 и отжимания 20·20·20.
    func testT67Edit() {
        continueAfterFailure = true
        var a = enter(); allowHealth(a); a.buttons["tab-diary"].firstMatch.tap(); sleep(3)
        let rows = by(a, "history-open-"); guard rows.firstMatch.waitForExistence(timeout: 8) else { XCTFail("нет записей"); return }
        let id = rows.firstMatch.identifier; rows.firstMatch.tap(); sleep(3)
        let title = a.staticTexts["done-round"]
        func row(_ n: Int) -> String { let r = a.buttons["done-row-\(n)"]; return r.waitForExistence(timeout: 6) ? r.label : "" }
        func openRow(_ n: Int) { let r = a.buttons["done-row-\(n)"]; reveal(a, r); r.tap(); _ = a.buttons["done-ok"].waitForExistence(timeout: 6) }
        func go(_ b: String) { let x = a.buttons[b]; reveal(a, x); x.tap(); sleep(1) }
        func kcal() -> Int { Int(a.staticTexts["session-kcal"].label) ?? 0 }
        reveal(a, title); XCTAssertEqual(title.label, "Круг 1 из 3"); XCTAssertTrue(row(0).contains("10"), row(0))
        // 12 вместо 10 — только в первом круге
        openRow(0); a.buttons["done-plus"].tap(); a.buttons["done-plus"].tap(); a.buttons["done-ok"].tap(); sleep(3)
        XCTAssertTrue(row(0).contains("12"), row(0))
        go("done-next"); XCTAssertEqual(title.label, "Круг 2 из 3"); XCTAssertTrue(row(0).contains("10") && !row(0).contains("12"), row(0))
        // вес ко второму упражнению во втором круге
        openRow(1); let kg = a.textFields["done-kg"]; kg.tap(); kg.typeText("7"); a.buttons["done-ok"].tap(); sleep(3)
        XCTAssertTrue(row(1).contains("+7"), row(1))
        // замена только в этом круге
        let was = row(0); openRow(0); a.buttons["done-replace"].tap(); let one = a.buttons["done-replace-one"].firstMatch; XCTAssertTrue(one.waitForExistence(timeout: 4)); one.tap(); sleep(2)
        let s = a.searchFields.firstMatch; _ = s.waitForExistence(timeout: 4); s.tap(); s.typeText("планка"); sleep(1)
        let e = by(a, "se-ex-").firstMatch; let name = e.label.components(separatedBy: ",")[0]; e.tap(); sleep(3)
        XCTAssertTrue(row(0).contains(name), "после замены: \(row(0)), ждали «\(name)», было \(was)")
        go("done-prev"); XCTAssertTrue(!row(0).contains(name), "замена задела первый круг: \(row(0))")
        // добавить и убрать из круга
        let before = by(a, "done-row-").count; go("done-add")
        let s2 = a.searchFields.firstMatch; _ = s2.waitForExistence(timeout: 4); s2.tap(); s2.typeText("приседания"); sleep(1); by(a, "se-ex-").firstMatch.tap()
        XCTAssertTrue(a.buttons["done-ok"].waitForExistence(timeout: 8), "после добавления не открылась строка"); a.buttons["done-ok"].tap(); sleep(3)
        XCTAssertEqual(by(a, "done-row-").count, before + 1)
        openRow(before); let rm = a.buttons["done-remove"]; reveal(a, rm); rm.tap(); let ok = a.buttons["done-remove-ok"].firstMatch; XCTAssertTrue(ok.waitForExistence(timeout: 4)); ok.tap(); sleep(3)
        XCTAssertEqual(by(a, "done-row-").count, before)
        XCTAssertFalse(a.staticTexts["done-error"].exists, a.staticTexts["done-error"].exists ? a.staticTexts["done-error"].label : "")
        dump(a, "done_rounds")
        // переживает перезапуск
        let k = kcal(); a = relaunch(); a.buttons["tab-diary"].firstMatch.tap(); sleep(3); let r = a.buttons[id]; _ = r.waitForExistence(timeout: 8); r.tap(); sleep(3)
        XCTAssertTrue(row(0).contains("12"), "после перезапуска: \(row(0))"); XCTAssertEqual(kcal(), k)
        go("done-next"); XCTAssertTrue(row(0).contains(name) && row(1).contains("+7"), "\(row(0)) | \(row(1))")
        // шапка правится отдельно и ничего в кругах не портит
        a.buttons["session-edit"].tap(); put(a, "se-min", "30"); a.buttons["se-save"].tap(); sleep(4)
        XCTAssertTrue(row(0).contains(name), "после правки шапки: \(row(0))")
        XCTAssertTrue(reveal(a, a.buttons["publish-photo"]), "нет кнопки фото")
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
