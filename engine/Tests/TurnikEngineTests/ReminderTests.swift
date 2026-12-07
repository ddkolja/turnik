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
