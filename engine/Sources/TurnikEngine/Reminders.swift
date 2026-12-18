import Foundation

/// Дни напоминаний о тренировке (правила старого приложения): ближайшие две недели; не в день тренировки
/// и не на следующий — «позанимайся» уместно только после двух дней без занятий.
public func reminderDates(now: Date, lastTrained: Date?, hour: Int, minute: Int, calendar: Calendar, days: Int = 14) -> [Date] {
    let today = calendar.startOfDay(for: now)
    return (0..<days).compactMap { offset in
        guard let day = calendar.date(byAdding: .day, value: offset, to: today),
              let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), fire > now else { return nil }
        if let last = lastTrained,
           let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: day).day, gap < 2 { return nil }
        return fire
    }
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
