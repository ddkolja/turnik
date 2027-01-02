#if os(watchOS)
import AVFoundation
import WatchKit
import TurnikEngine

/// Звук тренировки на часах: сигналы (те же `tick.wav` и `go.wav`, что у телефона) и голос, если его перенесли
/// с телефона на часы (`voiceOnWatch`). Правила фраз общие с телефоном — в движке (`Voice`, `SpokenNames`).
/// Выключаются и регулируются тем же экраном «Звук», что и на телефоне (`soundOn`, `signalsOn`, `signalVol`).
@MainActor
final class WatchCues {
    static let shared = WatchCues()
    private var player: AVAudioPlayer?
    /// Отдельный плеер на каждый сигнал: с одним общим «go» после «tick» звучал бы тик — файл не тот.
    private var players: [String: AVAudioPlayer] = [:]
    private var audioReady = false
    /// Звук в фоне (экран погас, телефон заблокирован): без активной сессии AVAudioSession watchOS глушит плеер.
    private func activateAudio() {
        guard !audioReady else { return }
        audioReady = true
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? s.setActive(true)
    }
    /// Музыка на часах тише только на время фразы.
    private func duck(_ on: Bool) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: on ? [.mixWithOthers, .duckOthers] : [.mixWithOthers])
    }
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
        // Последнее упражнение кончилось по таймеру.
        // Конец всех упражнений — один финальный сигнал (ответ владельца: два сигнала, а не четыре; «go» перед ним убран).
        if state.status == .finished, lastStatus == .running || lastStatus == .paused { say(sound: finishSound(finishedByPlan: state.finishedByPlan)) }
        if state.status == .paused, lastStatus == .running { say(sound: "paused"); return }
        if state.status == .running, lastStatus == .paused { say(sound: "resumed"); return }
        guard state.status == .running else { return }
        let held = hold.next(state: state, plan: plan, workout: workout)
        if !held.isEmpty { speak(held) }
        let remaining = Int((state.phaseRemaining ?? 0).rounded(.up))
        #if DEBUG
        UserDefaults.standard.set("run i=\(state.stepIndex) p=\(state.phase) r=\(remaining) pr=\(String(describing: state.phaseRemaining))", forKey: "cueProbe")
        #endif
        let phaseKey = "\(workout?.uuidString ?? "")-\(state.stepIndex)-\(state.phase)"
        let key = "\(phaseKey)-\(remaining)"
        guard key != lastKey else { return }
        let entering = phaseKey != lastPhaseKey
        let stepIndexMoved = state.stepIndex > 0
        lastKey = key; lastPhaseKey = phaseKey
        // Смена фазы: начало отдыха слышно и чувствуется (два толчка), старт упражнения — сигнал «пошёл».
        if entering {
            if state.phase == .exercise { play("go") }                          // начало — всегда
            else if state.phase == .rest, !state.byHand { restStarted() }        // сам отметил «сделал» — без сигнала
            else if state.phase == .intro, !state.byHand, stepIndexMoved { play("go") }
        }
        let (words, named) = names.next(workout: workout?.uuidString ?? "", phase: state.phase, stepIndex: state.stepIndex, plan: plan,
                                        remaining: remaining, entering: entering, byHand: state.byHand,
                                        repeats: state.repeatsStep, now: Date().timeIntervalSince1970)
        if voiceEnabled, !words.isEmpty { speak(words, delay: state.phase == .exercise ? 0.5 : 0); return }   // говорит — бип не накладываем
        guard state.phaseRemaining != nil,
              let name = cueName(phase: state.phase, stepIndex: state.stepIndex, plan: plan, remaining: remaining, entering: entering)
        else { return }
        // Слова «пять … один», «разминка», «заминка» — только когда голос на часах.
        if name == "tick" || name == "go" { play(name) } else if !named { say(sound: name) }
    }

    // MARK: Голос

    private var names = SpokenNames()
    private var hold = HoldVoice()
    private var voiceTask: Task<Void, Never>?
    private var speaking: AVAudioPlayer?
    private var voiceEnabled: Bool { enabled && WorkoutPrefs.bool(WorkoutPrefs.voiceOnWatch) }

    /// Записанная фраза из папки сигналов: «пауза», «продолжить», счёт перед стартом.
    private func say(sound name: String) {
        guard name != "tick", name != "go", name != "end",
              let u = Bundle.main.url(forResource: name, withExtension: "m4a") ?? Bundle.main.url(forResource: name, withExtension: "mp3") else { return }
        speak(urls: [u], note: name)
    }
    private func speak(_ files: [String], delay: Double = 0) { speak(urls: files.compactMap(VoiceFiles.url), note: files.joined(separator: " "), delay: delay) }

    /// Голос один: новая фраза обрывает прежнюю.
    private func speak(urls: [URL], note: String, delay: Double = 0) {
        guard voiceEnabled, !urls.isEmpty else { return }
        voiceTask?.cancel(); speaking?.stop()
        activateAudio()
        onPlay?(note)
        voiceTask = Task { @MainActor in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
            duck(true)
            defer { if !Task.isCancelled { duck(false) } }   // оборвала новая фраза — музыку вернёт она
            for u in urls {
                if Task.isCancelled { return }
                guard let p = try? AVAudioPlayer(contentsOf: u) else { continue }
                speaking = p
                p.volume = Float(d.object(forKey: "voiceVol") as? Double ?? 1)
                p.play()
                while p.isPlaying { if Task.isCancelled { p.stop(); return }; try? await Task.sleep(nanoseconds: 40_000_000) }
            }
        }
    }

    /// Проверка голоса с экрана «Звук».
    func previewVoice() { say(sound: "resumed") }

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
        if players[name] == nil {
            activateAudio()
            if let url = Bundle.main.url(forResource: name, withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) {
                p.prepareToPlay()
                players[name] = p
            } else {
                return done("нет файла \(name).wav")
            }
        }
        let p = players[name]
        p?.volume = volume
        p?.currentTime = 0
        let ok = p?.play() ?? false
        return done(ok ? "сигнал \(name)" : "звук не пошёл")
    }

    /// Начало отдыха: два толчка и два бипа подряд — его нельзя спутать с отсчётом секунд.
    func restStarted() {
        guard signalsEnabled || hapticsEnabled else { return }
        WKInterfaceDevice.current().play(.notification)
        play("go")
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 260_000_000)
            WKInterfaceDevice.current().play(.notification)
            play("go")
        }
    }
}
#endif
