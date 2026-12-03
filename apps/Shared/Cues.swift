#if os(iOS)
import AVFoundation
import TurnikEngine

/// Звуковые сигналы тренировки на телефоне. Правила перенесены из PlayerClient.tsx:
///  - перед самым первым стартом — словами «пять … один»;
///  - упражнение на повторы с заложенным временем: сигнал за 10 с и в последние 5 с;
///  - отдых и заставка основной части: сигнал в последние 3 с;
///  - вход в разминку/заминку — фраза; пауза и «продолжить» — фраза.
/// Звук выключается кнопкой в верхней панели (`soundOn`). Музыка других приложений приглушается, а не прерывается.
@MainActor
final class Cues {
    static let shared = Cues()
    private var players: [String: AVAudioPlayer] = [:]
    private var lastKey = ""
    private var lastPhaseKey = ""
    private var lastStatus: TurnikEngine.Status = .idle
    private var configured = false

    var enabled: Bool { UserDefaults.standard.object(forKey: "soundOn") as? Bool ?? true }

    func play(_ name: String, interrupt: Bool = false) {
        guard enabled else { return }
        if !configured {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.duckOthers])
            configured = true
        }
        try? AVAudioSession.sharedInstance().setActive(true)
        if interrupt { players.values.forEach { $0.stop() } }
        if players[name] == nil {
            guard let url = Bundle.main.url(forResource: name, withExtension: name == "tick" || name == "go" ? "wav" : "m4a") else { return }
            players[name] = try? AVAudioPlayer(contentsOf: url)
        }
        players[name]?.currentTime = 0
        players[name]?.play()
    }

    func update(state: WorkoutState, plan: [PlanStep], workout: UUID?) {
        defer { lastStatus = state.status }
        if state.status == .paused && lastStatus == .running { play("paused", interrupt: true); return }
        if state.status == .running && lastStatus == .paused { play("resumed", interrupt: true); return }
        guard state.status == .running, let r = state.phaseRemaining else { return }
        let remaining = Int(r.rounded(.up))
        let phaseKey = "\(workout?.uuidString ?? "")-\(state.stepIndex)-\(state.phase)"
        let key = "\(phaseKey)-\(remaining)"
        guard key != lastKey else { return }
        let entering = phaseKey != lastPhaseKey
        lastKey = key; lastPhaseKey = phaseKey
        if let name = cueName(phase: state.phase, stepIndex: state.stepIndex, plan: plan, remaining: remaining, entering: entering) {
            play(name, interrupt: name.hasPrefix("num"))
        }
    }
}
#endif
