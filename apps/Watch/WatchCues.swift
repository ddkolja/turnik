#if os(watchOS)
import AVFoundation
import WatchKit
import TurnikEngine

/// Сигналы тренировки на часах. Голоса на часах нет — только бипы отсчёта (те же `tick.wav`, что играет
/// телефон): последние секунды отдыха, заставки и упражнений с заложенным временем.
/// Выключаются и регулируются тем же экраном «Звук», что и на телефоне (`soundOn`, `signalsOn`, `signalVol`).
@MainActor
final class WatchCues {
    static let shared = WatchCues()
    private var player: AVAudioPlayer?
    private var fileMissing = false
    private var lastKey = ""
    private var lastPhaseKey = ""
    private var lastStatus: TurnikEngine.Status = .idle
    private var configured = false

    /// Что было последним (для отладочной строки внизу плеера: в эмуляторе звук не слышно).
    var onPlay: ((String) -> Void)?

    private var d: UserDefaults { .standard }
    private var enabled: Bool { d.object(forKey: "soundOn") as? Bool ?? true }
    private var signalsEnabled: Bool { enabled && (d.object(forKey: "signalsOn") as? Bool ?? true) }
    private var volume: Float { Float(d.object(forKey: "signalVol") as? Double ?? 1) }
    /// Вибрация работает и при выключенном звуке: на телефоне звук можно убрать, а идти по часам «на ощупь».
    private var hapticsEnabled: Bool { d.object(forKey: "hapticsOn") as? Bool ?? true }

    /// Отдых/заставка/упражнение с временем — последние секунды перед сменой шага.
    func update(state: WorkoutState, plan: [PlanStep], workout: UUID?) {
        defer { lastStatus = state.status }
        guard state.status == .running else { return }
        let remaining = Int((state.phaseRemaining ?? 0).rounded(.up))
        #if DEBUG
        UserDefaults.standard.set("run i=\(state.stepIndex) p=\(state.phase) r=\(remaining) pr=\(String(describing: state.phaseRemaining))", forKey: "cueProbe")
        #endif
        let phaseKey = "\(workout?.uuidString ?? "")-\(state.stepIndex)-\(state.phase)"
        let key = "\(phaseKey)-\(remaining)"
        guard key != lastKey else { return }
        let entering = phaseKey != lastPhaseKey
        lastKey = key; lastPhaseKey = phaseKey
        guard state.phaseRemaining != nil,
              let name = cueName(phase: state.phase, stepIndex: state.stepIndex, plan: plan, remaining: remaining, entering: entering)
        else { return }
        // Сигналы — только бипы; слова «разминка», «отдых», названия упражнений на часах не звучат.
        guard name == "tick" || name == "go" else { return }
        play(name)
    }

    /// Проверка сигнала с экрана «Звук»: играем бип, не дожидаясь тренировки.
    @discardableResult
    func playPreview() -> String { play("tick") }

    @discardableResult
    private func play(_ name: String) -> String {
        func done(_ note: String) -> String {
            #if DEBUG
            UserDefaults.standard.set(note, forKey: "lastSignal")   // проверка в эмуляторе: системный лог недоступен
            #endif
            onPlay?(note)
            return note
        }
        guard signalsEnabled || hapticsEnabled else { return done(tr("выключено")) }
        if hapticsEnabled { WKInterfaceDevice.current().play(name == "go" ? .start : .click) }
        guard signalsEnabled else { return done("вибрация") }
        if !configured {
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? s.setActive(true)
            configured = true
        }
        if player == nil && !fileMissing {
            if let url = Bundle.main.url(forResource: name, withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) {
                p.prepareToPlay()
                player = p
            } else {
                fileMissing = true
                return done("нет файла \(name).wav")
            }
        }
        player?.volume = volume
        player?.currentTime = 0
        let ok = player?.play() ?? false
        return done(ok ? "сигнал \(name)" : "звук не пошёл")
    }
}
#endif
