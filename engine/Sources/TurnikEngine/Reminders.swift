import Foundation

/// Дни напоминаний о тренировке (правила старого приложения): ближайшие две недели; не в день тренировки
/// и не на следующий — «позанимайся» уместно только после двух дней без занятий.
public func reminderDates(now: Date, lastTrained: Date?, hour: Int, minute: Int, calendar: Calendar, days: Int = 14, gap minGap: Int = 2) -> [Date] {
    let today = calendar.startOfDay(for: now)
    return (0..<days).compactMap { offset in
        guard let day = calendar.date(byAdding: .day, value: offset, to: today),
              let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), fire > now else { return nil }
        if let last = lastTrained,
           let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: day).day, gap < minGap { return nil }
        return fire
    }
}

/// Прошлая тренировка для расчёта напоминаний: начало и длительность.
public struct TrainingRun: Codable, Equatable, Sendable {
    public let at: Date
    public let seconds: Int
    public init(at: Date, seconds: Int) { self.at = at; self.seconds = seconds }
}

/// Через сколько дней после тренировки напоминать. Обычно через два; кто занимается реже — через свой обычный промежуток;
/// после тренировки в полтора раза длиннее обычной — на день позже. Не больше пяти дней. Мало данных — два.
public func reminderGap(runs: [TrainingRun], calendar: Calendar) -> Int {
    let byDay = Dictionary(grouping: runs) { calendar.startOfDay(for: $0.at) }.mapValues { $0.map(\.seconds).max() ?? 0 }
    let days = byDay.keys.sorted().suffix(10)
    guard days.count >= 4, let last = days.last else { return 2 }
    let gaps = zip(days, days.dropFirst()).map { calendar.dateComponents([.day], from: $0, to: $1).day ?? 1 }.sorted()
    let usual = days.dropLast().map { byDay[$0] ?? 0 }.sorted()
    let heavy = Double(byDay[last] ?? 0) >= 1.5 * Double(max(1, usual[usual.count / 2]))
    return min(5, max(2, gaps[(gaps.count - 1) / 2]) + (heavy ? 1 : 0))
}

/// Когда человек обычно тренируется: медиана времени начала последних 10 тренировок. Меньше трёх тренировок — nil
/// (остаётся время, выбранное человеком).
public func usualTrainingTime(starts: [Date], calendar: Calendar) -> (hour: Int, minute: Int)? {
    let last = starts.sorted().suffix(10)
    guard last.count >= 3 else { return nil }
    let minutes = last.map { d -> Int in let c = calendar.dateComponents([.hour, .minute], from: d); return (c.hour ?? 0) * 60 + (c.minute ?? 0) }.sorted()
    let mid = minutes.count / 2
    let m = minutes.count % 2 == 1 ? minutes[mid] : (minutes[mid - 1] + minutes[mid]) / 2
    return (m / 60, m % 60)
}
