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
