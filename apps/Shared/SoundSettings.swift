#if os(iOS)
import SwiftUI

/// Экран «Звук» плеера: общий выключатель, голос и сигналы по отдельности, у каждого своя громкость.
/// Открывается долгим нажатием на динамик в плеере и строкой «Звук» на паузе.
struct SoundSettings: View {
    /// Набор распевок: показать громкость и темп рояля (как панель «Фортепиано» старого плеера).
    var piano = false
    @AppStorage("soundOn") private var sound = true
    @AppStorage("voiceOn") private var voice = true
    @AppStorage("signalsOn") private var signals = true
    @AppStorage("namesOn") private var names = true
    @AppStorage("restVoiceOn") private var restVoice = true
    @AppStorage("autoRest") private var autoRest = false
    @AppStorage("sideRestSec") private var sideRest = 0
    @AppStorage("adaptiveTime") private var adaptive = false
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
                Section(tr("Таймеры")) {
                    Toggle(tr("Авто-отдых по таймеру"), isOn: $autoRest).accessibilityIdentifier("snd-autorest")
                    Toggle(tr("Адаптивное время"), isOn: $adaptive).accessibilityIdentifier("snd-adaptive")
                    HStack {
                        Text(tr("Отдых между сторонами, с"))
                        Spacer()
                        TextField("0", value: $sideRest, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                            .frame(width: 70, height: 44).accessibilityIdentifier("snd-siderest")
                            .onChange(of: sideRest) { _, v in if v > 3600 || v < 0 { sideRest = min(3600, max(0, v)) } }
                    }
                    Text(tr("Для упражнений на время на две стороны в основной части. В разминке и заминке отдыха нет. Действует со следующей тренировки.")).font(.footnote).foregroundStyle(.secondary)
                    Text(tr("«Авто-отдых»: по истечении заложенного времени упражнение само перейдёт на отдых. «Адаптивное время»: запоминает, сколько реально ушло на упражнение, и подстраивает следующие круги. Действует со следующей тренировки.")).font(.footnote).foregroundStyle(.secondary)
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
            .navigationTitle(tr("Звук"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { dismiss() }.accessibilityIdentifier("snd-done") } }
        }
        .preferredColorScheme(.dark)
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
