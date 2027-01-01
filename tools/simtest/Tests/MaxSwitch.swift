import XCTest

/// «На максимум» — переключатель поверх круговой и подходов (владелец, 31.12.2026).
extension Audit {
    func testMaxSwitch() {
        let a = enter(); card(a, reset: true)
        bySets(a)
        let was = firstItem(a).label
        let sw = a.switches["card-to-max"]
        note("max-переключатель", sw.waitForExistence(timeout: 4), "в карточке"); reveal(a, sw)
        func flip() { sw.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(2) }
        flip(); note("max-строка", firstItem(a).label.contains("макс"), "«\(was)» → «\(firstItem(a).label)»")
        reveal(a, sw); flip(); note("max-выключили", firstItem(a).label == was, "«\(firstItem(a).label)»")
        reveal(a, sw); flip()
        let w = a.switches["card-warmup-toggle"]; reveal(a, w); if w.value as? String == "1" { w.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap(); sleep(1) }
        a.buttons["card-start"].tap()
        let reps = a.staticTexts["reps"]
        for _ in 0..<30 where !reps.exists { if a.buttons["next"].exists { a.buttons["next"].tap() }; usleep(700_000) }
        dump(a, "max_set")
        let texts = { a.staticTexts.allElementsBoundByIndex.prefix(16).map(\.label).joined(separator: " | ") }
        note("max-подход с нуля", reps.label == "0", texts())
        note("max-без отсчёта", !a.buttons["time-minus"].exists, "кнопок «±10с» нет")
        a.buttons["next"].tap(); sleep(1)
        let last = a.buttons["last-open"]
        note("max-вписать на отдыхе", last.waitForExistence(timeout: 4), texts()); dump(a, "max_rest")
        note("max-впереди без числа", !a.staticTexts["next-reps"].exists, "«− N +» нет")
        last.tap(); let f = a.alerts.textFields.firstMatch; _ = f.waitForExistence(timeout: 4); f.typeText("27"); a.alerts.buttons["Сохранить"].tap(); sleep(1)
        note("max-вписалось", last.label.contains("27"), last.label)
        a.buttons["next"].tap(); sleep(1)
        note("max-второй подход", reps.label == "0", texts())
        quit(a)
    }
}
