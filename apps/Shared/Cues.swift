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
    /// Ключ последней отыгранной подсказки — общий для всех моделей: не даёт фразе прозвучать дважды.
    private static var globalKey = ""
    private var players: [String: AVAudioPlayer] = [:]
    private var lastKey = ""
    private var lastPhaseKey = ""
    private var lastStatus: TurnikEngine.Status = .idle
    private var configured = false

    var enabled: Bool { UserDefaults.standard.object(forKey: "soundOn") as? Bool ?? true }
    /// Настройки звука (экран «Звук»): голос и сигналы включаются и регулируются отдельно.
    var voiceEnabled: Bool { enabled && (UserDefaults.standard.object(forKey: "voiceOn") as? Bool ?? true) }
    var signalsEnabled: Bool { enabled && (UserDefaults.standard.object(forKey: "signalsOn") as? Bool ?? true) }
    var voiceVolume: Float { Float(UserDefaults.standard.object(forKey: "voiceVol") as? Double ?? 1) }
    var signalVolume: Float { Float(UserDefaults.standard.object(forKey: "signalVol") as? Double ?? 1) }
    /// Бипы (`tick`, `go`) — сигналы; всё остальное (цифры отсчёта, «пауза», «продолжить») — голос.
    private func isSignal(_ name: String) -> Bool { name == "tick" || name == "go" }

    /// Голос один: пока говорит одна фраза, другая её обрывает (иначе имя упражнения и отсчёт «пять…» звучали разом). Бипы не в счёт.
    private func stopVoice() {
        voiceTask?.cancel()
        speaking?.stop()
        for (n, p) in players where !isSignal(n) { p.stop() }
    }

    func play(_ name: String, interrupt: Bool = false) {
        guard isSignal(name) ? signalsEnabled : voiceEnabled else { return }
        if !isSignal(name) { stopVoice() }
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
        players[name]?.volume = isSignal(name) ? signalVolume : voiceVolume
        players[name]?.currentTime = 0
        players[name]?.play()
    }

    private var voiceTask: Task<Void, Never>?
    /// Что сказано последним (для проверки в отладочной сборке: в эмуляторе звук не слышно).
    var onSpeak: (([String]) -> Void)?
    /// Упражнение, которое уже назвали на подходе к старту (в конце отдыха): второй раз не повторяем.
    private static var announcedStepId = ""
    /// Последняя произнесённая фраза и время: одну и ту же фразу не говорим дважды.
    private static var lastPhrase = ""
    private static var lastPhraseAt = Date.distantPast
    /// Что уже сказано в этой тренировке (жёсткий замок: одна фраза — один раз за занятие).
    private static var spoken: Set<String> = []
    private static var spokenWorkout: UUID?

    /// Сказать голосом куски записей подряд (новая фраза обрывает прежнюю); `delay` — пауза перед началом.
    func speak(_ allFiles: [String], delay: Double = 0) {
        let d = UserDefaults.standard
        let restOn = d.object(forKey: "restVoiceOn") as? Bool ?? true, namesOn = d.object(forKey: "namesOn") as? Bool ?? true
        let files = allFiles.filter { $0 == "otdyh.mp3" ? restOn : namesOn }
        stopVoice()
        guard voiceEnabled, !files.isEmpty else { return }
        onSpeak?(files)
        voiceTask = Task { @MainActor in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
            for f in files {
                if Task.isCancelled { return }
                guard let url = Cues.voiceURL(f), let p = try? AVAudioPlayer(contentsOf: url) else { continue }
                if !configured { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.duckOthers]); configured = true }
                try? AVAudioSession.sharedInstance().setActive(true)
                speaking = p
                p.volume = voiceVolume
                p.play()
                while p.isPlaying { if Task.isCancelled { p.stop(); return }; try? await Task.sleep(nanoseconds: 40_000_000) }
            }
        }
    }
    private var speaking: AVAudioPlayer?

    /// «name/ex.m4a» → файл в папке голоса Voice/name.
    static func voiceURL(_ rel: String) -> URL? {
        let ns = rel as NSString
        let dir = ns.deletingLastPathComponent
        return Bundle.main.url(forResource: (ns.lastPathComponent as NSString).deletingPathExtension, withExtension: ns.pathExtension,
                               subdirectory: dir.isEmpty ? "Voice" : "Voice/\(dir)")
    }

    func update(state: WorkoutState, plan: [PlanStep], workout: UUID?) {
        defer { lastStatus = state.status }
        if state.status == .paused && lastStatus == .running { voiceTask?.cancel(); play("paused", interrupt: true); return }
        if state.status == .running && lastStatus == .paused { play("resumed", interrupt: true); return }
        guard state.status == .running else { return }
        let remaining = Int((state.phaseRemaining ?? 0).rounded(.up))
        let phaseKey = "\(workout?.uuidString ?? "")-\(state.stepIndex)-\(state.phase)"
        let key = "\(phaseKey)-\(remaining)"
        // Одна и та же фраза не должна звучать дважды: модели телефона и часов обновляются параллельно,
        // и без общего замка получалось эхо — голос налезал сам на себя.
        guard key != lastKey, key != Cues.globalKey else { return }
        Cues.globalKey = key
        let entering = phaseKey != lastPhaseKey
        lastKey = key; lastPhaseKey = phaseKey
        // Смена фазы слышна и без слов: старт упражнения — «пошёл», начало отдыха — два бипа подряд.
        if entering {
            if state.phase == .rest {
                play("go", interrupt: true)
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 260_000_000)
                    self?.play("go")
                }
            } else if state.phase == .exercise {
                play("go", interrupt: true)
            }
        }
        // Один голосовой канал: если есть что сказать словами (имя упражнения, «разминка», «отдых»),
        // говорим только это, а бипы отсчёта остаются сигналами. Иначе «пять…один» и название звучали разом.
        var say = Voice.cue(phase: state.phase, stepIndex: state.stepIndex, plan: plan, remaining: remaining, entering: entering)
        // Название звучит один раз. Если оно уже прозвучало в конце отдыха («следующее — отжимания»),
        // в момент старта упражнения молчим: раньше человек слышал его дважды подряд.
        var alreadyNamed = false
        if state.phase == .exercise, entering, "\(state.stepIndex)" == Cues.announcedStepId { say = []; alreadyNamed = true }
        // Название звучит один раз на упражнение: назвали на заставке («через 10 секунд — отжимания») —
        // в момент старта упражнения молчим, звучит только сигнал «пошёл».
        if state.phase == .intro, !say.isEmpty { Cues.announcedStepId = "\(state.stepIndex)" }
        if state.phase == .rest, remaining == min(8, plan[state.stepIndex].restSec) {
            Cues.announcedStepId = "\(state.stepIndex + 1)"
        }
        // Одна и та же фраза подряд — не повторяем (даже если состояние пришло повторно).
        let phrase = say.joined(separator: "|")
        if !phrase.isEmpty {
            if Cues.spokenWorkout != workout { Cues.spoken.removeAll(); Cues.spokenWorkout = workout }
            let once = "\(state.stepIndex)|\(state.phase)|\(phrase)"
            if Cues.spoken.contains(once) || (phrase == Cues.lastPhrase && Date().timeIntervalSince(Cues.lastPhraseAt) < 30) {
                say = []; alreadyNamed = true
            } else {
                Cues.spoken.insert(once)
                Cues.lastPhrase = phrase; Cues.lastPhraseAt = Date()
            }
        }
        if !say.isEmpty {
            speak(say, delay: state.phase == .exercise ? 0.5 : 0)
        } else if !alreadyNamed, state.phaseRemaining != nil,
                  let name = cueName(phase: state.phase, stepIndex: state.stepIndex, plan: plan, remaining: remaining, entering: entering) {
            play(name, interrupt: name.hasPrefix("num"))
        }
    }
}
#endif
