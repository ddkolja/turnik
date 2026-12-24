import XCTest

/// Вёрстка экранов тренировки измерениями (без скриншотов): всё в пределах экрана, элементы не налезают друг на друга.
/// Приложение (отладочная сборка) показывает образец по переменной TURNIK_DEMO.
@MainActor
final class PlayLayout: XCTestCase {
    func testLayout() {
        var report = ""
        for kind in ["work", "rest", "long", "time", "sides", "restsides", "stage", "cool", "sets", "setsrest"] {
            let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
            app.launchEnvironment["TURNIK_DEMO"] = kind
            app.launch()
            XCTAssertTrue(app.staticTexts["step"].firstMatch.waitForExistence(timeout: 20), kind)
            sleep(1)
            let screen = app.windows.firstMatch.frame
            report += "== \(kind) экран \(Int(screen.width))x\(Int(screen.height))\n"
            var seen: [(String, CGRect)] = []
            for id in ["status", "rest-value", "step", "side", "set", "reps", "reps-minus", "reps-plus", "prep-value", "prep-minus", "prep-plus", "rest-minus", "rest-plus", "set-time", "round", "back", "next", "pause", "progress", "target-left", "portions", "rest-elapsed"] {
                let e = app.descendants(matching: .any)[id].firstMatch
                guard e.exists else { continue }
                let f = e.frame
                // Самое длинное название на 40 мм — четыре строки; меньше высоты значит часть обрезана.
                if id == "step", kind == "long", screen.width < 180 {
                    // Известная проблема (TROUBLES, T-53): на 40 мм самое длинное название обрезается двумя строками.
                    XCTExpectFailure("T-53") { XCTAssertGreaterThanOrEqual(f.height, 55, "длинное название не влезло целиком") }
                }
                report += "\(id)\(id == "step" ? " шрифт=\(e.value ?? "?")" : "") x=\(Int(f.minX)) y=\(Int(f.minY)) w=\(Int(f.width)) h=\(Int(f.height))\n"
                XCTAssertTrue(screen.insetBy(dx: -1, dy: -1).contains(f), "\(kind): \(id) вне экрана \(f)")
                if id == "step" { XCTAssertGreaterThanOrEqual(Int(e.value as? String ?? "") ?? 0, kind == "long" ? 13 : kind.hasPrefix("rest") ? 10 : 13, "\(kind): название мелкое") }
                // «статус» и «сколько осталось» — две подписи одного заголовка, рамка статуса у него общая.
                for (other, g) in seen where !(id == "rest-value" && other == "status") {
                    let i = f.intersection(g)
                    // Круглые кнопки по бокам числа имеют область касания шире значка — 3 pt допуска.
                    // Рамка крупного числа выше самих цифр: строки вплотную к нему заходят в неё на поля шрифта (до 5 pt).
                    let slack: CGFloat = [id, other].contains { $0 == "reps" || $0 == "prep-value" } ? 5 : 3
                    XCTAssertFalse(!i.isNull && i.width > 3 && i.height > slack, "\(kind): \(id) налезает на \(other): \(i)")
                }
                if id == "next" { XCTAssertLessThanOrEqual(f.maxY, screen.height - 14, "\(kind): нижний ряд лежит на указателе страниц") }
                seen.append((id, f))
            }
            app.terminate()
        }
        print("LAYOUT\n\(report)LAYOUTEND")
    }

    /// Настройки тренировки с паузы: по ширине помещаются и переключаются.
    func testSettings() {
        let app = XCUIApplication(bundleIdentifier: "net.dieza.turnik2.watchkitapp")
        app.launchEnvironment["TURNIK_DEMO"] = "pause"
        app.launch()
        let link = app.buttons["settings-link"]
        // На чистом симуляторе сверху висит системный запрос «Здоровья» — закрыть, иначе он ест смахивания.
        let health = XCUIApplication(bundleIdentifier: "com.apple.Carousel").buttons["Закрыть"]
        if health.waitForExistence(timeout: 4) { health.tap(); sleep(1) }
        for _ in 0..<2 { app.swipeLeft(); usleep(500_000) }   // третья страница паузы
        for _ in 0..<6 where !(link.exists && link.isHittable) { app.swipeUp() }
        XCTAssertTrue(link.exists && link.isHittable, "на паузе нет «Настройки»")
        link.tap()
        let screen = app.windows.firstMatch.frame
        var report = ""
        for id in ["autopause", "set-autorest", "set-adaptive", "set-nudge"] {
            let t = app.switches[id].firstMatch
            for _ in 0..<6 where !(t.exists && t.isHittable) { app.swipeUp() }
            XCTAssertTrue(t.exists && t.isHittable, "нет \(id)")
            XCTAssertTrue(t.frame.minX >= -1 && t.frame.maxX <= screen.width + 1, "\(id) шире экрана \(t.frame)")   // список прокручивается, по высоте строка может выглядывать
            let before = t.value as? String
            t.tap(); usleep(700_000)
            XCTAssertNotEqual(t.value as? String, before, "\(id) не переключается")
            report += "\(id) \(before ?? "?") -> \(t.value as? String ?? "?") h=\(Int(t.frame.height))\n"
            t.tap(); usleep(700_000)   // вернуть как было
        }
        print("SETTINGS\n\(report)SETTINGSEND")
    }
}
