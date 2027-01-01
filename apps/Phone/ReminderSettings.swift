import SwiftUI
import TurnikEngine

struct ReminderSettings: View {
    @AppStorage("reminder.enabled") private var on = true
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
            Text(denied ? tr("Уведомления запрещены в настройках телефона.") : tr("После двух дней без тренировки, в то время, когда вы обычно занимаетесь. Занимаетесь реже или прошлая тренировка была намного длиннее обычной — напомним позже."))
                .font(.footnote).foregroundStyle(T.textSecondary)
        }
    }
}
