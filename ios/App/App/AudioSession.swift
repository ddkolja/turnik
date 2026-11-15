import Foundation
import AVFoundation
import Capacitor
import UIKit

/// Аудио-сессия приложения.
///
/// ПОЧЕМУ ЗВУК ПРОПАДАЛ. Первая версия включала сессию перед каждой подсказкой и
/// ВЫКЛЮЧАЛА её, как только очередь пустела — ради того, чтобы музыка приглушалась
/// только на время голоса. Это и убивало звук:
///   • setActive(false) в фоне или при погашенном экране iOS может не дать включить
///     обратно, и подсказки замолкают до конца тренировки;
///   • включение сессии идёт через мост Capacitor асинхронно, а воспроизведение
///     стартует сразу — клип успевал начаться при выключенной сессии;
///   • после звонка, будильника или переключения приложений сессию гасит система,
///     и её никто не поднимал обратно.
///
/// ТЕПЕРЬ. Сессия настраивается и включается один раз при запуске и НИКОГДА
/// не выключается. Плюс приложение само поднимает её обратно после звонка,
/// после возврата из фона и после сброса медиа-служб. Цена — музыка не приглушается
/// на время подсказки, голос звучит поверх неё в полную силу. Это осознанный обмен:
/// пропавший звук хуже неприглушённой музыки.
final class AudioSessionManager {
    static let shared = AudioSessionManager()
    private init() {}

    private var configured = false
    private var keepAlive: AVAudioPlayer?

    func setup() {
        // Только настраиваем. НЕ включаем: включённая при запуске сессия забирала звук
        // у музыки, стоило просто открыть приложение. Включается она теперь в начале
        // тренировки (startKeepAlive) и после звонка — если тренировка идёт.
        configure()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleInterruption(_:)),
                       name: AVAudioSession.interruptionNotification, object: nil)
        // Сброс медиа-служб — классическая причина «звук пропал навсегда»:
        // все настройки сессии обнуляются, и без переустановки ничего не звучит.
        nc.addObserver(self, selector: #selector(handleReset),
                       name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleForeground),
                       name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    /// Приглушать ли чужую музыку на время подсказки. Переключается на лету,
    /// БЕЗ выключения сессии — именно выключение когда-то и убивало звук.
    private(set) var ducking = false

    func configure() { applyCategory() }

    private func applyCategory() {
        var options: AVAudioSession.CategoryOptions = [.mixWithOthers]
        if ducking { options.insert(.duckOthers) }
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,          // слышно в бесшумном режиме, переживает блокировку экрана
                mode: .spokenAudio, // режим для речи
                options: options
            )
            configured = true
        } catch {
            NSLog("AudioSession: не удалось настроить — \(error.localizedDescription)")
        }
    }

    /// Включить или выключить приглушение чужого звука.
    func setDucking(_ on: Bool) {
        guard on != ducking else { return }
        ducking = on
        applyCategory()
        activate()
    }

    /// Включить сессию. Вызывается при запуске и каждый раз, когда что-то могло её сбить.
    @discardableResult
    func activate() -> Bool {
        if !configured { configure() }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            return true
        } catch {
            NSLog("AudioSession: не удалось включить — \(error.localizedDescription)")
            return false
        }
    }

    @objc private func handleInterruption(_ n: Notification) {
        guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        // Звонок закончился — поднимаем сессию обратно, иначе подсказки замолчат навсегда.
        if type == .ended, workoutActive { activate() }
    }

    @objc private func handleReset() {
        configured = false
        configure()
        activate()
    }

    /// Идёт ли тренировка. Выставляется, когда страница включает и выключает
    /// беззвучный держатель — то есть ровно на время занятия.
    private(set) var workoutActive = false

    /// МУЗЫКА ГАСЛА ПРИ ПЕРЕХОДЕ В ПРИЛОЖЕНИЕ. Раньше сессия включалась при КАЖДОМ
    /// возврате в приложение, даже когда никакой тренировки нет, — и iOS отдавала
    /// звук нам, выключая чужую музыку. Теперь звук трогаем только во время тренировки.
    @objc private func handleForeground() {
        guard workoutActive else { return }
        activate()
    }

    // MARK: - Тишина, которая держит тренировку живой
    //
    // ВТОРАЯ ПРИЧИНА ПРОПАДАНИЯ ЗВУКА. Между подсказками приложение молчит.
    // Стоит погасить экран — и iOS усыпляет его целиком: замолкает не только голос,
    // замирает сам таймер тренировки, потому что JavaScript в этот момент не работает.
    // Права на фоновое аудио мало: система держит приложение живым, только пока оно
    // ДЕЙСТВИТЕЛЬНО что-то проигрывает.
    //
    // Поэтому на всю тренировку включаем беззвучный зацикленный звук. Так делают
    // навигаторы и интервальные таймеры. Он не слышен, музыке не мешает
    // (сессия подмешивается к чужому звуку), но приложение не засыпает,
    // таймер идёт, а аудио-сессия остаётся горячей.

    /// Кусочек тишины в формате WAV. Пишем во временный файл — так не нужно
    /// тащить бинарный файл в проект и следить за ним при сборке.
    private func silenceFileURL() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("turnik-silence.wav")
        if FileManager.default.fileExists(atPath: url.path) { return url }

        let sampleRate = 44100, seconds = 1, channels = 2, bits = 16
        let dataSize = sampleRate * seconds * channels * bits / 8
        var d = Data()
        func le32(_ v: Int) { var x = UInt32(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func le16(_ v: Int) { var x = UInt16(v).littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }

        d.append(contentsOf: Array("RIFF".utf8)); le32(36 + dataSize)
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); le32(16); le16(1); le16(channels)
        le32(sampleRate); le32(sampleRate * channels * bits / 8)
        le16(channels * bits / 8); le16(bits)
        d.append(contentsOf: Array("data".utf8)); le32(dataSize)
        d.append(Data(count: dataSize)) // сами сэмплы — нули, то есть тишина

        do { try d.write(to: url); return url } catch {
            NSLog("AudioSession: не смог создать файл тишины — \(error.localizedDescription)")
            return nil
        }
    }

    func startKeepAlive() {
        workoutActive = true
        activate()
        activate()
        if keepAlive?.isPlaying == true { return }
        guard let url = silenceFileURL() else { return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1   // бесконечно
            p.volume = 0.0         // ровно ноль: слышно ничего, но для системы это воспроизведение
            p.prepareToPlay()
            p.play()
            keepAlive = p
        } catch {
            NSLog("AudioSession: не смог запустить тишину — \(error.localizedDescription)")
        }
    }

    func stopKeepAlive() {
        workoutActive = false
        keepAlive?.stop()
        keepAlive = nil
    }

    var keepAliveRunning: Bool { keepAlive?.isPlaying == true }

    // MARK: - Голосовые подсказки — нативно
    //
    // ПОЧЕМУ МУЗЫКА ОСТАНАВЛИВАЛАСЬ НА ТРЕНИРОВКЕ. Подсказки играла страница обычным <audio>.
    // WebKit, когда страница что-то проигрывает, сам переключает звук приложения
    // в категорию Playback БЕЗ «подмешиваться к чужому звуку» (MediaSessionManagerCocoa:
    // hasAudibleAudioOrVideoMediaType → MediaPlayback; AudioSessionIOS ставит её без опций) —
    // и iOS останавливает музыку. Настройка приложения при этом затирается.
    // Поэтому в приложении подсказки играет AVAudioPlayer на нашей сессии с mixWithOthers:
    // WebKit в звук не вмешивается вовсе, музыка продолжает играть.

    private var clipPlayer: AVAudioPlayer?
    private var clipDone: ((Bool) -> Void)?
    private var clipToken = 0
    private let clipDelegate = ClipDelegate()

    private final class ClipDelegate: NSObject, AVAudioPlayerDelegate {
        var onEnd: (() -> Void)?
        func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
            DispatchQueue.main.async { self.onEnd?() }
        }
        func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
            DispatchQueue.main.async { self.onEnd?() }
        }
    }

    /// Сыграть фразу. done(true) — доиграла, done(false) — перебили, остановили или не скачалась.
    /// Вызывать на главном потоке.
    func playClip(url: URL, volume: Float, done: @escaping (Bool) -> Void) {
        clipToken += 1
        let token = clipToken
        finishClip(false)          // предыдущая фраза обрывается, её ожидание завершается
        clipDone = done
        // Категорию ставим заново перед каждой фразой: её могла сменить веб-часть
        configure()
        activate()
        cachedClip(url) { [weak self] file in
            guard let self, token == self.clipToken else { return }
            guard let file, let p = try? AVAudioPlayer(contentsOf: file) else { self.finishClip(false); return }
            p.volume = max(0, min(1, volume))
            p.delegate = self.clipDelegate
            self.clipDelegate.onEnd = { [weak self] in
                guard let self, token == self.clipToken else { return }
                self.finishClip(true)
            }
            p.prepareToPlay()
            if p.play() { self.clipPlayer = p } else { self.finishClip(false) }
        }
    }

    func stopClip() {
        clipToken += 1
        finishClip(false)
    }

    private func finishClip(_ ok: Bool) {
        clipPlayer?.stop()
        clipPlayer = nil
        let d = clipDone
        clipDone = nil
        d?(ok)
    }

    // MARK: - Расписание подсказок
    //
    // ПОЧЕМУ В ФОНЕ НЕ БЫЛО ЗВУКА. Стоит заблокировать экран или свернуть приложение —
    // iOS замораживает страницу целиком (по журналу сервера: ни одного запроса, пока телефон
    // в кармане). Подсказки по времени запускала страница, поэтому они молчали, а при
    // пробуждении срывались пачкой. Теперь страница заранее отдаёт сюда график: что и в какую
    // миллисекунду сыграть. Нативная часть в фоне не спит (держит беззвучный звук
    // тренировки) и играет всё вовремя — и не останавливая музыку.

    struct Cue {
        let at: Double       // мс от 1970
        let urls: [URL]
        let volume: Float
        let key: String      // один и тот же ключ не звучит дважды (3 минуты)
        let interrupt: Bool  // оборвать то, что звучит, и начать сразу (отсчёт 5-4-3-2-1)
    }
    private var cues: [Cue] = []
    private var cueTimer: DispatchSourceTimer?
    private var cueQueue: [(URL, Float)] = []
    private var cueBusy = false
    private var cueGen = 0
    private var playedKeys: [String: Date] = [:]

    /// Заменить график целиком. Главный поток.
    func scheduleCues(_ list: [Cue]) {
        cues = list.sorted { $0.at < $1.at }
        // Файлы качаем сразу, пока страница жива: в кармане играть надо без сети
        for c in cues { for u in c.urls { cachedClip(u) { _ in } } }
        armCueTimer()
    }

    func clearCues() {
        cues.removeAll()
        cueTimer?.cancel()
        cueTimer = nil
    }

    private func armCueTimer() {
        cueTimer?.cancel()
        cueTimer = nil
        guard let first = cues.first else { return }
        let delay = max(0, first.at / 1000 - Date().timeIntervalSince1970)
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + delay, leeway: .milliseconds(15))
        t.setEventHandler { [weak self] in self?.fireDueCues() }
        t.resume()
        cueTimer = t
    }

    private func fireDueCues() {
        let nowMs = Date().timeIntervalSince1970 * 1000
        let due = cues.filter { $0.at <= nowMs + 30 }
        cues.removeAll { $0.at <= nowMs + 30 }
        let cutoff = Date().addingTimeInterval(-180)
        playedKeys = playedKeys.filter { $0.value > cutoff }
        for c in due {
            // Опоздала больше чем на 2 секунды (приложение стояло) — пачкой не играем
            if nowMs - c.at > 2000 { continue }
            if !c.key.isEmpty {
                if playedKeys[c.key] != nil { continue }
                playedKeys[c.key] = Date()
            }
            if c.interrupt {
                cueGen += 1
                cueQueue = c.urls.map { ($0, c.volume) }
                cueBusy = false
                playNextCue()
            } else {
                cueQueue.append(contentsOf: c.urls.map { ($0, c.volume) })
                if !cueBusy { playNextCue() }
            }
        }
        armCueTimer()
    }

    /// Звуки одного момента — по очереди. Перебили (фраза по нажатию) — остаток не играем.
    private func playNextCue() {
        guard !cueQueue.isEmpty else { cueBusy = false; return }
        let (url, volume) = cueQueue.removeFirst()
        cueBusy = true
        let gen = cueGen
        playClip(url: url, volume: volume) { [weak self] ok in
            guard let self, gen == self.cueGen else { return }
            if ok { self.playNextCue() } else { self.cueQueue.removeAll(); self.cueBusy = false }
        }
    }

    /// Файлы озвучки лежат на телефоне: скачиваются один раз, дальше играют без сети и без задержки.
    private func cachedClip(_ url: URL, _ completion: @escaping (URL?) -> Void) {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("voice", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = url.path.split(separator: "/").joined(separator: "_")
        let local = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: local.path) { completion(local); return }
        URLSession.shared.downloadTask(with: url) { tmp, response, _ in
            var result: URL? = nil
            if let tmp, (response as? HTTPURLResponse)?.statusCode == 200 {
                try? FileManager.default.removeItem(at: local)
                if (try? FileManager.default.moveItem(at: tmp, to: local)) != nil { result = local }
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }
}

@objc(AudioSessionPlugin)
public class AudioSessionPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "AudioSessionPlugin"
    public let jsName = "AudioSession"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "configure", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "duck", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "unduck", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "revive", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setDucking", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startKeepAlive", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopKeepAlive", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "state", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "play", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopPlay", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scheduleCues", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "clearCues", returnType: CAPPluginReturnPromise),
    ]

    @objc func configure(_ call: CAPPluginCall) {
        AudioSessionManager.shared.configure()
        call.resolve(["ok": AudioSessionManager.shared.activate()])
    }

    /// Раньше включала приглушение. Теперь просто следит, что сессия жива —
    /// плеер зовёт её перед каждой подсказкой, и это лечит звук само собой.
    @objc func duck(_ call: CAPPluginCall) {
        call.resolve(["ok": AudioSessionManager.shared.activate()])
    }

    /// Раньше выключала сессию — именно из-за этого пропадал звук. Теперь ничего
    /// не выключает: сессия живёт всю тренировку.
    @objc func unduck(_ call: CAPPluginCall) {
        call.resolve(["ok": true])
    }

    /// Явное «вернуть звук» — для кнопки в плеере.
    @objc func revive(_ call: CAPPluginCall) {
        AudioSessionManager.shared.configure()
        call.resolve(["ok": AudioSessionManager.shared.activate()])
    }

    /// Приглушать ли чужую музыку, пока приложение говорит.
    @objc func setDucking(_ call: CAPPluginCall) {
        AudioSessionManager.shared.setDucking(call.getBool("enabled") ?? false)
        call.resolve(["ok": true, "ducking": AudioSessionManager.shared.ducking])
    }

    /// Тренировка началась — держим приложение живым до самого конца.
    @objc func startKeepAlive(_ call: CAPPluginCall) {
        AudioSessionManager.shared.startKeepAlive()
        call.resolve(["ok": AudioSessionManager.shared.keepAliveRunning])
    }

    /// Тренировка закончилась — отпускаем, чтобы не жечь батарею впустую.
    @objc func stopKeepAlive(_ call: CAPPluginCall) {
        AudioSessionManager.shared.stopKeepAlive()
        call.resolve(["ok": true])
    }

    /// Сыграть подсказку нативно. Ответ приходит, когда фраза доиграла: { finished }.
    /// Играем только файлы своего сайта.
    @objc func play(_ call: CAPPluginCall) {
        guard let s = call.getString("url"), let url = URL(string: s),
              url.scheme == "https", url.host == "turnik.dieza.net" else {
            call.resolve(["finished": false]); return
        }
        let volume = Float(call.getDouble("volume") ?? 1)
        DispatchQueue.main.async {
            AudioSessionManager.shared.playClip(url: url, volume: volume) { ok in
                call.resolve(["finished": ok])
            }
        }
    }

    /// График подсказок: [{ at, files, volume, key, interrupt }]. Заменяет прежний целиком.
    @objc func scheduleCues(_ call: CAPPluginCall) {
        func num(_ v: JSValue?) -> Double? {
            if let n = v as? NSNumber { return n.doubleValue }
            if let d = v as? Double { return d }
            if let i = v as? Int { return Double(i) }
            return nil
        }
        var list: [AudioSessionManager.Cue] = []
        for o in call.getArray("cues", JSObject.self) ?? [] {
            guard let at = num(o["at"]), let files = o["files"] as? JSArray else { continue }
            let urls = files.compactMap { ($0 as? String).flatMap(URL.init(string:)) }
                .filter { $0.scheme == "https" && $0.host == "turnik.dieza.net" }
            guard !urls.isEmpty else { continue }
            list.append(AudioSessionManager.Cue(
                at: at, urls: urls, volume: Float(num(o["volume"]) ?? 1),
                key: o["key"] as? String ?? "", interrupt: o["interrupt"] as? Bool ?? false))
        }
        DispatchQueue.main.async {
            AudioSessionManager.shared.scheduleCues(list)
            call.resolve(["ok": true, "count": list.count])
        }
    }

    @objc func clearCues(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            AudioSessionManager.shared.clearCues()
            call.resolve(["ok": true])
        }
    }

    @objc func stopPlay(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            AudioSessionManager.shared.stopClip()
            call.resolve(["ok": true])
        }
    }

    @objc func state(_ call: CAPPluginCall) {
        let s = AVAudioSession.sharedInstance()
        call.resolve([
            "category": s.category.rawValue,
            "mode": s.mode.rawValue,
            "otherAudioPlaying": s.isOtherAudioPlaying,
            "outputs": s.currentRoute.outputs.map { $0.portType.rawValue },
            "keepAlive": AudioSessionManager.shared.keepAliveRunning,
            "ducking": AudioSessionManager.shared.ducking,
        ])
    }
}
