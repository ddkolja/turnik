import Foundation
import AVFoundation
import WatchKit

/// Голос и сигналы на часах — те же файлы, что играет телефон.
///
/// Каждый файл скачивается ОДИН раз и остаётся на часах. Играем всегда с диска
/// через AVAudioPlayer: сеть в момент подсказки не участвует, поэтому нет ни пауз
/// перед словом, ни очереди из недокачанных плееров, из-за которой приложение
/// упиралось в ресурсы и подвисало.
final class WatchAudio: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
    static let shared = WatchAudio()

    // MARK: - Настройки (те же, что в плеере телефона)

    private static func flag(_ key: String, _ def: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? def
    }
    private static func num(_ key: String, _ def: Double) -> Double {
        UserDefaults.standard.object(forKey: key) as? Double ?? def
    }
    var announceNames: Bool { Self.flag("turnik_announce", true) }
    var signalsOn: Bool { Self.flag("turnik_signals", true) }
    var restVoiceOn: Bool { Self.flag("turnik_restvoice", true) }
    var signalVolume: Float { Float(Self.num("turnik_vol_signal", 1.0)) }
    var voiceVolume: Float { Float(Self.num("turnik_vol_voice", 1.0)) }
    var duckOthers: Bool { Self.flag("turnik_duck", false) }

    // MARK: - Состояние

    private let lock = NSLock()
    private var queue: [(path: String, signal: Bool)] = []
    private var player: AVAudioPlayer?
    private var playing = false
    /// Файлы, уже лежащие на часах: путь → файл на диске
    private var cached: [String: URL] = [:]
    /// Что сейчас качается — чтобы не качать одно и то же дважды
    private var loading = Set<String>()

    private let session = URLSession(configuration: {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 8
        c.waitsForConnectivity = false
        return c
    }())

    private lazy var dir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("voice", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    private override init() { super.init() }

    // MARK: - Сессия

    func activate() {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .spokenAudio,
                              options: duckOthers ? [.duckOthers] : [.mixWithOthers])
            try s.setActive(true)
        } catch {
            NSLog("audio session: \(error.localizedDescription)")
        }
        // Сигналы нужны каждую секунду отсчёта — держим их на диске заранее
        prefetch(["/voice/tick.wav", "/voice/go.wav", "/voice/end.wav", "/voice/otdyh.mp3",
                  "/voice/finished.mp3", "/voice/phrase/paused.m4a", "/voice/phrase/resumed.m4a",
                  "/voice/phrase/skipped.m4a"])
    }

    /// Сессию не гасим до конца тренировки: после деактивации watchOS
    /// не всегда пускает звук обратно, и подсказки замолкают до конца занятия.
    func finish() { stop() }

    func stop() {
        lock.lock()
        queue.removeAll()
        let p = player
        player = nil
        playing = false
        lock.unlock()
        p?.stop()
    }

    // MARK: - Очередь

    /// Проиграть подряд несколько записей.
    /// interrupt — оборвать то, что играет сейчас (новое упражнение важнее старой фразы).
    func play(_ paths: [String], signal: Bool = false, interrupt: Bool = false) {
        guard !paths.isEmpty else { return }
        if signal && !signalsOn { return }
        if interrupt { stop() }

        lock.lock()
        // Очередь не копим бесконечно: если что-то пошло не так, лучше промолчать,
        // чем накапливать десятки отложенных фраз.
        if queue.count > 8 { queue.removeFirst(queue.count - 8) }
        queue.append(contentsOf: paths.map { (path: $0, signal: signal) })
        let idle = !playing
        lock.unlock()

        if idle { next() }
    }

    private func next() {
        lock.lock()
        guard !queue.isEmpty else { playing = false; lock.unlock(); return }
        let item = queue.removeFirst()
        playing = true
        let file = cached[item.path]
        lock.unlock()

        if let file {
            start(file, volume: item.signal ? signalVolume : voiceVolume)
        } else {
            // Файла ещё нет — качаем и играем, когда придёт. Не пришёл за 8 секунд:
            // идём дальше, тренировка важнее подсказки.
            download(item.path) { [weak self] url in
                guard let self else { return }
                if let url {
                    self.start(url, volume: item.signal ? self.signalVolume : self.voiceVolume)
                } else {
                    self.next()
                }
            }
        }
    }

    private func start(_ file: URL, volume: Float) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.start(file, volume: volume) }
            return
        }
        do {
            let p = try AVAudioPlayer(contentsOf: file)
            p.delegate = self
            p.volume = volume
            lock.lock(); player = p; lock.unlock()
            if !p.play() { next() }
        } catch {
            next()
        }
    }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        lock.lock(); player = nil; lock.unlock()
        next()
    }

    func audioPlayerDecodeErrorDidOccur(_ p: AVAudioPlayer, error: Error?) {
        lock.lock(); player = nil; lock.unlock()
        next()
    }

    // MARK: - Файлы

    /// Скачать заранее, не мешая тренировке.
    func prefetch(_ paths: [String]) {
        for p in paths where cachedURL(p) == nil {
            download(p) { _ in }
        }
    }

    private func cachedURL(_ path: String) -> URL? {
        lock.lock(); defer { lock.unlock() }
        if let u = cached[path] { return u }
        let f = dir.appendingPathComponent(fileName(path))
        if FileManager.default.fileExists(atPath: f.path) {
            cached[path] = f
            return f
        }
        return nil
    }

    private func fileName(_ path: String) -> String {
        path.replacingOccurrences(of: "/", with: "_")
    }

    private func download(_ path: String, done: @escaping (URL?) -> Void) {
        if let u = cachedURL(path) { done(u); return }

        lock.lock()
        if loading.contains(path) { lock.unlock(); done(nil); return }
        loading.insert(path)
        lock.unlock()

        guard let url = URL(string: Api.base + path) else {
            lock.lock(); loading.remove(path); lock.unlock()
            done(nil); return
        }

        session.dataTask(with: url) { [weak self] data, resp, _ in
            guard let self else { return }
            let ok = (resp as? HTTPURLResponse)?.statusCode == 200
            var saved: URL?
            if ok, let data, !data.isEmpty {
                let f = self.dir.appendingPathComponent(self.fileName(path))
                if (try? data.write(to: f, options: .atomic)) != nil {
                    saved = f
                    self.lock.lock(); self.cached[path] = f; self.lock.unlock()
                }
            }
            self.lock.lock(); self.loading.remove(path); self.lock.unlock()
            done(saved)
        }.resume()
    }

    // MARK: - Готовые подсказки, как на телефоне

    /// Название упражнения и сколько делать. Файлы те же, что на телефоне.
    func announce(_ s: Step) {
        guard announceNames, !s.exerciseId.isEmpty else { return }
        play(filesFor(s), interrupt: true)
    }

    /// Заранее скачать озвучку ближайших упражнений — чтобы слово звучало сразу.
    func prefetchSteps(_ steps: [Step]) {
        prefetch(steps.prefix(6).flatMap { filesFor($0) })
    }

    private func filesFor(_ s: Step) -> [String] {
        guard !s.exerciseId.isEmpty else { return [] }
        var files = ["/voice/name/\(s.exerciseId).m4a"]
        if s.isTime {
            let d = max(1, s.seconds)
            if d <= 30 {
                files.append("/voice/numword/\(d).m4a")
                files.append("/voice/unit/\(plural(d, "sekunda", "sekundy", "sekund")).m4a")
            } else {
                let set = [5, 8, 10, 15, 18, 20, 22, 25, 30, 32, 35, 40, 45, 50, 60, 90, 120]
                let nearest = set.min(by: { abs($0 - d) < abs($1 - d) }) ?? 30
                files.append("/voice/secs/\(nearest).m4a")
            }
        } else {
            let r = max(1, s.reps)
            if s.perSide {
                if r <= 60 { files.append("/voice/reps_side/\(r).m4a") }
            } else if r <= 30 {
                files.append("/voice/numword/\(r).m4a")
                files.append("/voice/unit/\(plural(r, "povtor", "povtora", "povtorov")).m4a")
            } else if r <= 150 {
                files.append("/voice/reps/\(r).m4a")
            }
        }
        return files
    }

    func tick() { play(["/voice/tick.wav"], signal: true) }
    func go() { play(["/voice/go.wav"], signal: true) }

    /// Конец подхода: сигнал и, если включено, слово «отдых»
    func rest() {
        var seq = ["/voice/end.wav"]
        if restVoiceOn { seq.append("/voice/otdyh.mp3") }
        play(seq, interrupt: true)
    }

    func phrase(_ name: String) { play(["/voice/phrase/\(name).m4a"], interrupt: true) }
}
