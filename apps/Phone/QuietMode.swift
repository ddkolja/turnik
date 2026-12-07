import SwiftUI
import TurnikEngine

/// Тишина на тренировке. Включает и выключает «Не беспокоить» команда пользователя из приложения «Команды»:
/// сами приложения чужие уведомления заглушить не могут.
@MainActor
enum Quiet {
    static let enabledKey = "quietOn"
    static let errorKey = "quietError"
    static var onName: String { tr("Turnik тишина") }
    static var offName: String { tr("Turnik звук") }
    private static var running = false

    static func update(state: WorkoutState, workout: UUID?) {
        // Открыть «Команды» можно только пока приложение на экране; иначе сделаем, когда человек вернётся.
        guard UIApplication.shared.applicationState == .active, !running else { return }
        let d = UserDefaults.standard
        let active = state.status == .running || state.status == .paused
        // Старту даём разойтись (часы, «Здоровье»), и только потом уходим в «Команды».
        if active && state.activeElapsed < 3 { return }
        let action = quietAction(enabled: d.bool(forKey: enabledKey), active: active, workout: workout,
                                 attempted: d.string(forKey: "quietAttempt").flatMap(UUID.init), isOn: d.bool(forKey: "quietIsOn"))
        guard let action else { return }
        if action == .on { d.set(workout?.uuidString, forKey: "quietAttempt") }
        d.set(action == .on, forKey: "quietIsOn")
        run(action == .on ? onName : offName)
    }

    static func run(_ name: String) {
        guard let url = shortcutURL(name: name, callback: "turnik2") else { return }
        running = true
        UserDefaults.standard.set(false, forKey: errorKey)
        UIApplication.shared.open(url) { ok in
            Task { @MainActor in
                running = false
                if !ok { failed() }
            }
        }
    }

    private static func failed() {
        let d = UserDefaults.standard
        d.set(true, forKey: errorKey)
        d.set(false, forKey: "quietIsOn")
    }

    /// Возврат из «Команд»: `turnik2://quiet/ok` или `turnik2://quiet/error`.
    static func handle(_ url: URL) {
        guard url.scheme == "turnik2", url.host == "quiet" else { return }
        if url.path == "/error" { failed() }
    }
}

struct QuietSettingsView: View {
    @AppStorage("quietOn") private var on = false
    @AppStorage("quietError") private var error = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section {
                Toggle(tr("«Не беспокоить» на тренировке"), isOn: $on).accessibilityIdentifier("quiet-on")
            } footer: {
                Text(tr("На старте и после финиша Turnik на секунду открывает «Команды» и запускает ваши команды. Приложения не могут сами отключить чужие уведомления — это делает только фокусирование."))
            }
            Section(tr("Настроить один раз")) {
                step("1", tf("В «Командах» создайте команду «%@»: добавьте действие про фокусирование и выберите «Не беспокоить» — включить.", Quiet.onName))
                step("2", tf("Создайте вторую — «%@»: то же действие, но выключить.", Quiet.offName))
                step("3", tr("Чтобы молчали и часы: «Настройки» → «Фокусирование» → «Общий доступ устройств»."))
                Button(tr("Открыть «Команды»")) { if let u = URL(string: "shortcuts://") { openURL(u) } }.accessibilityIdentifier("quiet-open")
            }
            Section(tr("Проверить")) {
                Button(tr("Включить тишину сейчас")) { Quiet.run(Quiet.onName) }.accessibilityIdentifier("quiet-test-on")
                Button(tr("Выключить")) { Quiet.run(Quiet.offName) }.accessibilityIdentifier("quiet-test-off")
                if error { Text(tr("Команда не запустилась: проверьте, что она есть и называется точно так.")).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("quiet-error") }
            }
        }
        .navigationTitle(tr("Тишина на тренировке")).navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ n: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(n).font(.headline).foregroundStyle(.tint)
            Text(text).font(.subheadline)
        }
    }
}
