#if os(iOS)
import SwiftUI

/// Экран «Звук» плеера: общий выключатель, голос и сигналы по отдельности, у каждого своя громкость.
/// Открывается долгим нажатием на динамик в плеере и строкой «Звук» на паузе.
struct SoundSettings: View {
    @AppStorage("soundOn") private var sound = true
    @AppStorage("voiceOn") private var voice = true
    @AppStorage("signalsOn") private var signals = true
    @AppStorage("voiceVol") private var voiceVol = 1.0
    @AppStorage("signalVol") private var signalVol = 1.0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(tr("Звук в тренировке"), isOn: $sound).accessibilityIdentifier("snd-master")
                }
                Section(tr("Голос")) {
                    Toggle(tr("Голос называет упражнения"), isOn: $voice).accessibilityIdentifier("snd-voice")
                    volume($voiceVol, id: "snd-voice-vol").disabled(!voice)
                }.disabled(!sound)
                Section(tr("Сигналы")) {
                    Toggle(tr("Сигналы таймера"), isOn: $signals).accessibilityIdentifier("snd-signals")
                    volume($signalVol, id: "snd-signal-vol").disabled(!signals)
                }.disabled(!sound)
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
