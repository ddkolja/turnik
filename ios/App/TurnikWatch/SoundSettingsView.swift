import SwiftUI

/// Настройки звука — те же, что в плеере на телефоне:
/// названия упражнений, сигналы отсчёта, слово «отдых» и две отдельные громкости.
struct SoundSettingsView: View {
    @AppStorage("turnik_announce") private var announce = true
    @AppStorage("turnik_signals") private var signals = true
    @AppStorage("turnik_restvoice") private var restVoice = true
    @AppStorage("turnik_vol_signal") private var signalVol = 1.0
    @AppStorage("turnik_vol_voice") private var voiceVol = 1.0
    @AppStorage("turnik_duck") private var duck = false

    var body: some View {
        List {
            Toggle(isOn: $announce) {
                Text("Названия упражнений").font(.system(size: 13, weight: .semibold))
            }
            Toggle(isOn: $signals) {
                Text("Сигналы отсчёта").font(.system(size: 13, weight: .semibold))
            }
            Toggle(isOn: $restVoice) {
                Text("Голос «отдых»").font(.system(size: 13, weight: .semibold))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Громкость сигналов").font(.system(size: 11, weight: .semibold))
                Slider(value: $signalVol, in: 0...1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Громкость голоса").font(.system(size: 11, weight: .semibold))
                Slider(value: $voiceVol, in: 0...1)
            }

            Toggle(isOn: $duck) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Приглушать музыку").font(.system(size: 13, weight: .semibold))
                    Text("на время подсказки").font(.system(size: 9)).foregroundStyle(T.dim)
                }
            }
        }
        .tint(T.accent)
        .navigationTitle("Звук")
        .navigationBarTitleDisplayMode(.inline)
    }
}
