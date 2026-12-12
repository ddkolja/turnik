#if os(iOS)
import AVFoundation
import TurnikEngine

/// Рояль для распевок (перенос из старого плеера): пока идёт упражнение с рисунком нот, звучит аккорд и распевка,
/// каждый повтор на полутон выше, после шестого — сброс. Пауза, отдых, выключенный звук — тишина сразу.
/// Партитура — `VocalScore` в движке; здесь только звук: записанные ноты рояля (Salamander Grand Piano, CC-BY 3.0,
/// `Piano/CREDITS.txt`), подстроенные по высоте, и зальная реверберация.
@MainActor final class VocalPiano {
    static let shared = VocalPiano()

    static let volumeKey = "pianoVol", tempoKey = "pianoTempo"
    static var volume: Double { UserDefaults.standard.object(forKey: volumeKey) as? Double ?? 0.8 }
    static var tempo: Double { UserDefaults.standard.object(forKey: tempoKey) as? Double ?? 1 }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let reverb = AVAudioUnitReverb()
    private let rate = 44_100.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
    /// Начало каждой записанной ноты (моно, первые секунды — дальше распевке не нужно).
    private var samples: [Int: [Float]] = [:]
    private var wired = false
    /// Что играет сейчас (упражнение и шаг); пусто — тишина.
    private var playing = ""
    private var exercise = "", base = 50, transpose = 0
    /// Номер запуска: колбэки остановленного запуска ничего не досылают.
    private var generation = 0

    /// Вызывается на каждом обновлении плеера. `stepKey` различает шаги, чтобы новое упражнение начиналось с низа.
    func update(exercise: String, voice: String?, active: Bool, stepKey: String) {
        let want = active && Cues.shared.enabled && Self.volume > 0 && VocalScore.plays(exercise) ? stepKey : ""
        player.volume = Float(Self.volume) * Cues.shared.voiceVolume
        guard want != playing else { return }
        stop()
        playing = want
        guard !want.isEmpty else { return }
        self.exercise = exercise; base = VocalScore.baseMidi(voice: voice); transpose = 0
        start()
    }

    func stop() {
        generation += 1
        playing = ""
        if wired { player.stop() }
    }

    private func start() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? s.setActive(true)
        if !wired {
            reverb.loadFactoryPreset(.largeHall)
            reverb.wetDryMix = 18
            engine.attach(player); engine.attach(reverb)
            engine.connect(player, to: reverb, format: format)
            engine.connect(reverb, to: engine.mainMixerNode, format: format)
            NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.restartAfterRouteChange() }
            }
            wired = true
        }
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { playing = ""; return }
        let g = generation
        enqueue(g); enqueue(g)   // повтор впереди: стык без щелчка и паузы
        player.play()
    }

    /// Наушники вынули или подключили — движок останавливается сам; продолжаем с того же места распевки.
    private func restartAfterRouteChange() {
        guard !playing.isEmpty else { return }
        generation += 1
        player.stop()
        start()
    }

    private func enqueue(_ g: Int) {
        guard g == generation, let ph = VocalScore.phrase(exercise: exercise, base: base, transpose: transpose, tempo: Self.tempo),
              let buf = render(ph) else { return }
        transpose = VocalScore.nextTranspose(transpose)
        #if DEBUG
        dump(buf)
        #endif
        player.scheduleBuffer(buf, completionCallbackType: .dataConsumed) { [weak self] _ in
            Task { @MainActor in self?.enqueue(g) }
        }
    }

    #if DEBUG
    /// Проверка в симуляторе (звук там не слышно): `TURNIK_PIANO_DUMP=1` — каждый собранный повтор в Documents/piano-N.caf.
    private var dumped = 0
    private func dump(_ buf: AVAudioPCMBuffer) {
        guard ProcessInfo.processInfo.environment["TURNIK_PIANO_DUMP"] != nil, dumped < 4 else { return }
        dumped += 1
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("piano-\(dumped).caf")
        if let f = try? AVAudioFile(forWriting: url, settings: format.settings) { try? f.write(from: buf) }
    }
    #endif

    // MARK: Сборка звука одного повтора

    private func render(_ ph: VocalScore.Phrase) -> AVAudioPCMBuffer? {
        let n = Int(ph.length * rate)
        guard n > 0, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)), let out = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = AVAudioFrameCount(n)
        for i in 0..<n { out[i] = 0 }
        for note in ph.notes { addNote(note, into: out, count: n) }
        if let gl = ph.glide { addGlide(gl, into: out, count: n) }
        for i in 0..<n { out[i] = max(-1, min(1, out[i])) }
        return buf
    }

    /// Огибающая старого плеера: атака 12 мс, держится до 70% длины, затем экспоненциально гаснет к концу хвоста.
    private static func envelope(_ t: Double, peak: Double, attack: Double, holdUntil: Double, end: Double) -> Double {
        let floor = 0.0001
        if t < attack { return floor * pow(peak / floor, t / attack) }
        if t < holdUntil { return peak }
        if t >= end { return 0 }
        return peak * pow(floor / peak, (t - holdUntil) / (end - holdUntil))
    }

    private func addNote(_ note: VocalScore.Note, into out: UnsafeMutablePointer<Float>, count n: Int) {
        let (m, shift) = VocalScore.sample(for: note.midi)
        guard let src = sample(m) else { return }
        let step = pow(2, Double(shift) / 12)
        let start = Int(note.start * rate)
        let end = note.dur + note.tail
        let frames = min(Int(end * rate), n - start)
        guard frames > 0 else { return }
        let peak = min(0.95, max(0.02, note.gain))
        for i in 0..<frames {
            let pos = Double(i) * step
            let j = Int(pos)
            guard j + 1 < src.count else { break }
            let frac = Float(pos - Double(j))
            let v = src[j] + (src[j + 1] - src[j]) * frac
            let t = Double(i) / rate
            out[start + i] += v * Float(Self.envelope(t, peak: peak, attack: 0.012, holdUntil: note.dur * 0.7, end: end))
        }
    }

    /// Сирена: синус скользит на октаву вверх и обратно.
    private func addGlide(_ gl: VocalScore.Glide, into out: UnsafeMutablePointer<Float>, count n: Int) {
        func freq(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
        let f0 = freq(gl.from), f1 = freq(gl.to)
        let start = Int(gl.start * rate)
        let end = gl.dur + 0.2
        let frames = min(Int(end * rate), n - start)
        guard frames > 0 else { return }
        var phase = 0.0
        for i in 0..<frames {
            let t = Double(i) / rate
            let half = gl.dur / 2
            let f = t < half ? f0 * pow(f1 / f0, t / half) : f1 * pow(f0 / f1, min(1, (t - half) / half))
            phase += 2 * .pi * f / rate
            let e = Self.envelope(t, peak: gl.gain, attack: 0.06, holdUntil: gl.dur - 0.2, end: end)
            out[start + i] += Float(sin(phase) * e)
        }
    }

    /// Начало записанной ноты (3 с, моно). Читается один раз при первом обращении.
    private func sample(_ midi: Int) -> [Float]? {
        if let s = samples[midi] { return s }
        guard let url = Bundle.main.url(forResource: String(midi), withExtension: "mp3", subdirectory: "Piano"),
              let file = try? AVAudioFile(forReading: url) else { return nil }
        let want = AVAudioFrameCount(min(Double(file.length), 3.0 * file.processingFormat.sampleRate))
        guard let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: want), (try? file.read(into: buf, frameCount: want)) != nil,
              let ch = buf.floatChannelData else { return nil }
        let chans = Int(buf.format.channelCount), len = Int(buf.frameLength)
        var mono = [Float](repeating: 0, count: len)
        for c in 0..<chans { for i in 0..<len { mono[i] += ch[c][i] / Float(chans) } }
        samples[midi] = mono
        return mono
    }
}
#endif
