import Foundation
import UserNotifications
import TurnikEngine

/// Напоминание о тренировке: местные уведомления на ближайшие дни. Дни считает `reminderDates`.
@MainActor
enum Reminders {
    private static let prefix = "turnik-day-"
    private static let d = UserDefaults.standard
    /// По умолчанию включено (владелец, 18.12): человек может выключить в настройках телефона.
    static var enabled: Bool { d.object(forKey: "reminder.enabled") as? Bool ?? true }
    /// Время напоминания: когда человек обычно тренируется (медиана последних тренировок), иначе выбранное им.
    static var hour: Int { usualTrainingTime(starts: starts, calendar: .current)?.hour ?? chosenHour }
    static var minute: Int { usualTrainingTime(starts: starts, calendar: .current)?.minute ?? chosenMinute }
    static var chosenHour: Int { d.object(forKey: "reminder.hour") as? Int ?? 19 }
    static var chosenMinute: Int { d.object(forKey: "reminder.minute") as? Int ?? 0 }
    /// Начала прошлых тренировок (последние 10): по ним считается обычное время.
    private static var starts: [Date] { (d.array(forKey: "reminder.starts") as? [Date]) ?? [] }
    private static func remember(starts new: [Date]) { d.set(Array(Set(starts + new).sorted().suffix(10)), forKey: "reminder.starts") }
    /// Последние тренировки с длительностью: по ним решается, через сколько дней напоминать.
    private static var runs: [TrainingRun] { d.data(forKey: "reminder.runs").flatMap { try? JSONDecoder().decode([TrainingRun].self, from: $0) } ?? [] }
    private static func remember(runs new: [TrainingRun]) {
        d.set(try? JSONEncoder().encode(Array((runs.filter { r in !new.contains { $0.at == r.at } } + new).sorted { $0.at < $1.at }.suffix(20))), forKey: "reminder.runs")
    }
    private static var lastTrained: Date? { d.object(forKey: "reminder.lastTrained") as? Date }

    static func askPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Тренировка была (здесь, на часах или записана на сервере).
    static func trained(at date: Date, seconds: Int = 0) {
        guard date > (lastTrained ?? .distantPast) else { return }
        d.set(date, forKey: "reminder.lastTrained")
        remember(starts: [date]); remember(runs: [TrainingRun(at: date, seconds: seconds)])
        Task { await refill() }
    }

    /// Пересчитать расписание: прежние напоминания снимаются и ставятся заново.
    static func refill() async {
        await clear()
        guard enabled else { return }
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current, gap = reminderGap(runs: runs, calendar: cal)
        for fire in reminderDates(now: Date(), lastTrained: lastTrained, hour: hour, minute: minute, calendar: cal, gap: gap) {
            let c = UNMutableNotificationContent()
            c.title = tr("Время тренировки")
            let day = lastTrained.flatMap { cal.dateComponents([.day], from: cal.startOfDay(for: $0), to: cal.startOfDay(for: fire)).day } ?? 99
            c.body = day <= 2 ? tr("Турник ждёт. Даже 15 минут сохранят серию.") : tr("Турник ждёт. Хватит и 15 минут.")   // после двух дней отдыха серии уже нет
            c.sound = .default
            let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            try? await center.add(UNNotificationRequest(identifier: "\(prefix)\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)", content: c,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// Убрать всё запланированное и уже показанное — на время тренировки и при выключении.
    static func clear() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let shown = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(prefix) }
        center.removeDeliveredNotifications(withIdentifiers: shown)
    }

    /// Начала тренировок с сервера (телефон и часы читают одинаково).
    private static func history() async -> [TrainingRun]? {
        struct Row: Decodable { let startedAt: String; let durationSec: Int? }
        guard Net.signedIn, let d = try? await Net.call("GET", "v1/history?limit=200"),
              let rows = try? JSONDecoder().decode([Row].self, from: d) else { return nil }
        let a = ISO8601DateFormatter(); a.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let b = ISO8601DateFormatter(); b.formatOptions = [.withInternetDateTime]
        return rows.compactMap { r in (a.date(from: r.startedAt) ?? b.date(from: r.startedAt)).map { TrainingRun(at: $0, seconds: r.durationSec ?? 0) } }
    }

    private static var inWorkout: UUID?

    /// Пока идёт тренировка, наши напоминания молчат; после неё расписание возвращается.
    static func update(state: WorkoutState, workout: UUID?) {
        let active = state.status == .running || state.status == .paused
        if active {
            guard inWorkout == nil else { return }
            inWorkout = workout
            Task { await clear() }
        } else if inWorkout != nil {
            inWorkout = nil
            if state.status == .finished && !state.results.isEmpty { trained(at: Date(), seconds: Int(state.summary.duration)) }
            else { Task { await refill() } }
        }
    }

    /// При открытии приложения: учесть тренировки с часов и других устройств и дополнить расписание.
    static func sync() async {
        guard enabled, inWorkout == nil, Net.signedIn || lastTrained != nil else { return }
        _ = await askPermission()   // спросит только один раз, пока человек не решил
        if let all = await history(), let last = all.map(\.at).max() {
            d.set(max(last, lastTrained ?? .distantPast), forKey: "reminder.lastTrained")
            remember(starts: all.map(\.at)); remember(runs: all)
        }
        await refill()
    }
}
