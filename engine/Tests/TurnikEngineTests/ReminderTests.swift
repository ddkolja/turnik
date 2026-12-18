import Testing
import Foundation
@testable import TurnikEngine

@Suite("Когда напоминать о тренировке")
struct ReminderTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Moscow")!; return c }
    private func date(_ d: Int, _ h: Int = 12, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
    private func days(_ dates: [Date]) -> [Int] { dates.map { cal.component(.day, from: $0) } }

    @Test("на две недели вперёд, каждый день в заданное время")
    func ahead() {
        let r = reminderDates(now: date(7), lastTrained: nil, hour: 19, minute: 30, calendar: cal)
        #expect(days(r) == Array(7...20))
        #expect(cal.component(.hour, from: r[0]) == 19 && cal.component(.minute, from: r[0]) == 30)
    }

    @Test("сегодняшнее время уже прошло — начинаем с завтра")
    func passed() {
        #expect(days(reminderDates(now: date(7, 20), lastTrained: nil, hour: 19, minute: 0, calendar: cal)).first == 8)
    }

    @Test("в день тренировки и на следующий не напоминаем: один день отдыха — часть плана")
    func rest() {
        #expect(days(reminderDates(now: date(7), lastTrained: date(7, 9), hour: 19, minute: 0, calendar: cal)).first == 9)
        #expect(days(reminderDates(now: date(7), lastTrained: date(6, 23), hour: 19, minute: 0, calendar: cal)).first == 8)
        #expect(days(reminderDates(now: date(7), lastTrained: date(5), hour: 19, minute: 0, calendar: cal)).first == 7)
    }
}

@Suite("Обычное время тренировки")
struct UsualTimeTests {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Tallinn")!; return c }
    private func at(_ day: Int, _ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))! }

    @Test("медиана времени начала последних тренировок")
    func median() {
        let starts = [at(1, 18, 10), at(2, 18, 40), at(3, 19, 0), at(4, 7, 0)]
        let t = usualTrainingTime(starts: starts, calendar: cal)
        #expect(t?.hour == 18 && t?.minute == 25)   // 7:00, 18:10, 18:40, 19:00: середина двух средних (18:10 и 18:40)
    }

    @Test("мало данных — обычного времени нет, остаётся выбранное человеком")
    func tooFew() {
        #expect(usualTrainingTime(starts: [], calendar: cal) == nil)
        #expect(usualTrainingTime(starts: [at(1, 18, 0), at(2, 18, 0)], calendar: cal) == nil)
    }

    @Test("берутся только последние 10 тренировок")
    func lastTen() {
        let old = (1...10).map { at($0, 7, 0) }
        let recent = (11...20).map { at($0, 20, 0) }
        let t = usualTrainingTime(starts: old + recent, calendar: cal)
        #expect(t?.hour == 20 && t?.minute == 0)
    }
}
