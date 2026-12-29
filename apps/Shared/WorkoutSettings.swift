#if os(iOS)
import SwiftUI

/// Настройки тренировки на телефоне: автопауза, таймеры, напоминания и звук. Всё действует сразу.
/// Открывается шестерёнкой в плеере, долгим нажатием на динамик и строкой «Настройки» на паузе.
struct WorkoutSettings: View {
    /// Набор распевок: показать громкость и темп рояля (как панель «Фортепиано» старого плеера).
    var piano = false
    @AppStorage("soundOn") private var sound = true
    @AppStorage("voiceOn") private var voice = true
    @AppStorage("signalsOn") private var signals = true
    @AppStorage("namesOn") private var names = true
    @AppStorage("restVoiceOn") private var restVoice = true
    @AppStorage(WorkoutPrefs.sideRest) private var sideRest = 0
    @State private var sideRestWas = 0
    @AppStorage("voiceVol") private var voiceVol = 1.0
    @AppStorage("signalVol") private var signalVol = 1.0
    @AppStorage("stepNotes") private var stepNotes = false
    @AppStorage(VocalPiano.volumeKey) private var pianoVol = 0.8
    @AppStorage(VocalPiano.tempoKey) private var pianoTempo = 1.0
    @State private var notesDenied = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PrefToggle(title: tr("Разминка"), key: WorkoutPrefs.warmupOn, id: "snd-warmup")
                    PrefToggle(title: tr("Заминка"), key: WorkoutPrefs.cooldownOn, id: "snd-cooldown")
                } footer: { Text(tr("Выключенная убирается из идущей тренировки и не добавляется в следующие.")) }
                Section(tr("Автопауза через 3 минуты")) {
                    PrefToggle(title: tr("В круговой и других форматах"), key: WorkoutPrefs.autoPause, id: "snd-autopause")
                    PrefToggle(title: tr("«По подходам»"), key: WorkoutPrefs.autoPauseSets, id: "snd-autopause-sets")
                }
                Section {
                    PrefToggle(title: tr("Авто-отдых по таймеру"), key: WorkoutPrefs.autoRest, id: "snd-autorest")
                    PrefToggle(title: tr("Адаптивное время"), key: WorkoutPrefs.adaptive, id: "snd-adaptive")
                    HStack {
                        Text(tr("Отдых между сторонами, с"))
                        Spacer()
                        TextField("0", value: $sideRest, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                            .frame(width: 70, height: 44).accessibilityIdentifier("snd-siderest")
                            .onChange(of: sideRest) { _, v in if v > 3600 || v < 0 { sideRest = min(3600, max(0, v)) } }
                    }
                } header: { Text(tr("Таймеры")) } footer: {
                    Text(tr("«Авто-отдых»: по истечении расчётного времени упражнение само перейдёт на отдых. «Адаптивное время»: подстраивает следующие круги под ваш темп. Отдых между сторонами — для упражнений на время. В «подходах» таймеров нет."))
                }
                Section {
                    PrefToggle(title: tr("Напоминать о паузе"), key: WorkoutPrefs.nudge, id: "snd-nudge")
                } footer: { Text(tr("Уведомление каждые 5 минут, пока тренировка на паузе.")) }
                Section {
                    Toggle(tr("Звук в тренировке"), isOn: $sound).accessibilityIdentifier("snd-master")
                }
                Section(tr("Голос")) {
                    Toggle(tr("Голос называет упражнения"), isOn: $voice).accessibilityIdentifier("snd-voice")
                    Toggle(tr("Названия и повторы"), isOn: $names).accessibilityIdentifier("snd-names").disabled(!voice)
                    Toggle(tr("Голос «отдых»"), isOn: $restVoice).accessibilityIdentifier("snd-rest").disabled(!voice)
                    volume($voiceVol, id: "snd-voice-vol").disabled(!voice)
                }.disabled(!sound)
                Section(tr("Сигналы")) {
                    Toggle(tr("Сигналы таймера"), isOn: $signals).accessibilityIdentifier("snd-signals")
                    volume($signalVol, id: "snd-signal-vol").disabled(!signals)
                }.disabled(!sound)
                if piano {
                    Section(tr("Фортепиано")) {
                        HStack { Text(tr("Громкость")); Spacer(); Text("\(Int((pianoVol * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary) }
                        Slider(value: $pianoVol, in: 0...1).accessibilityIdentifier("snd-piano-vol").accessibilityLabel(tr("Громкость"))
                        HStack { Text(tr("Темп")); Spacer(); Text(String(format: "%.1f×", pianoTempo)).monospacedDigit().foregroundStyle(.secondary) }
                        Slider(value: $pianoTempo, in: 0.6...1.6).accessibilityIdentifier("snd-piano-tempo").accessibilityLabel(tr("Темп"))
                    }.disabled(!sound)
                }
                Section {
                    Toggle(tr("Упражнение в уведомлениях"), isOn: $stepNotes).accessibilityIdentifier("snd-notes")
                        .onChange(of: stepNotes) { _, on in
                            guard on else { return }
                            Task { if !(await StepNotes.askPermission()) { stepNotes = false; notesDenied = true } }
                        }
                    Text(notesDenied ? tr("Уведомления запрещены в настройках телефона.") : tr("Короткое уведомление на каждый шаг — видно на очках и часах. На паузе и после тренировки снимается."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    NavigationLink(tr("Тишина на тренировке")) { QuietSettingsView() }.accessibilityIdentifier("snd-quiet")
                }
                Section { Text(tr("Звук идёт и при выключенном экране; музыка других приложений приглушается на время фразы.")).font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle(tr("Настройки тренировки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("snd-done") } }
        }
        .preferredColorScheme(.dark)
        // Число вводят по цифрам: в тренировку уходит итог, а не каждая цифра.
        .onAppear { sideRestWas = sideRest }
        .onDisappear { if sideRest != sideRestWas { WorkoutPrefs.changed(WorkoutPrefs.sideRest) } }
    }

    private func volume(_ v: Binding<Double>, id: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
            Slider(value: v, in: 0.1...1).accessibilityIdentifier(id).accessibilityLabel(tr("Громкость"))
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
        }
    }
}
#endif
