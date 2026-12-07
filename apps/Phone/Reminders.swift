import SwiftUI
import UserNotifications
import TurnikEngine

/// Напоминание о тренировке: местные уведомления на ближайшие дни. Дни считает `reminderDates`.
@MainActor
enum Reminders {
    private static let prefix = "turnik-day-"
    private static let d = UserDefaults.standard
    static var enabled: Bool { d.bool(forKey: "reminder.enabled") }
    static var hour: Int { d.object(forKey: "reminder.hour") as? Int ?? 19 }
    static var minute: Int { d.object(forKey: "reminder.minute") as? Int ?? 0 }
    private static var lastTrained: Date? { d.object(forKey: "reminder.lastTrained") as? Date }

    static func askPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Тренировка была (здесь, на часах или записана на сервере).
    static func trained(at date: Date) {
        guard date > (lastTrained ?? .distantPast) else { return }
        d.set(date, forKey: "reminder.lastTrained")
        Task { await refill() }
    }

    /// Пересчитать расписание: прежние напоминания снимаются и ставятся заново.
    static func refill() async {
        await clear()
        guard enabled else { return }
        let center = UNUserNotificationCenter.current()
        let cal = Calendar.current
        for fire in reminderDates(now: Date(), lastTrained: lastTrained, hour: hour, minute: minute, calendar: cal) {
            let c = UNMutableNotificationContent()
            c.title = tr("Время тренировки")
            c.body = tr("Турник ждёт. Даже 15 минут сохранят серию.")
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
            if state.status == .finished && !state.results.isEmpty { trained(at: Date()) }
            else { Task { await refill() } }
        }
    }

    /// При открытии приложения: учесть тренировки с часов и других устройств и дополнить расписание.
    static func sync() async {
        guard enabled, inWorkout == nil else { return }
        if let last = (try? await API.shared.history())?.map(\.startedAt).max() { d.set(max(last, lastTrained ?? .distantPast), forKey: "reminder.lastTrained") }
        await refill()
    }
}

struct ReminderSettings: View {
    @AppStorage("reminder.enabled") private var on = false
    @AppStorage("reminder.hour") private var hour = 19
    @AppStorage("reminder.minute") private var minute = 0
    @State private var denied = false

    private var time: Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date() },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); hour = c.hour ?? 19; minute = c.minute ?? 0; Task { await Reminders.refill() } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(tr("Напоминать о тренировке"), isOn: $on).accessibilityIdentifier("reminder-on")
                .onChange(of: on) { _, v in
                    Task {
                        if v, !(await Reminders.askPermission()) { on = false; denied = true; return }
                        if v { denied = false; await Reminders.sync() } else { await Reminders.clear() }
                    }
                }
            if on { DatePicker(tr("Время"), selection: time, displayedComponents: .hourAndMinute).accessibilityIdentifier("reminder-time") }
            Text(denied ? tr("Уведомления запрещены в настройках телефона.") : tr("Только если вы не тренировались два дня подряд."))
                .font(.footnote).foregroundStyle(T.textSecondary)
        }
    }
}
