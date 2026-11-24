import Foundation
import Capacitor
import WatchConnectivity
import WebKit

/// Мост «телефон → часы».
///
/// У часов нет входа в аккаунт: cookie живёт только в приложении на телефоне.
/// Поэтому телефон берёт у сервера отдельный пропуск и передаёт его на часы —
/// один раз. Дальше часы работают с сервером сами, даже если телефон далеко.
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    private override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func start() { _ = WCSession.default }

    /// Живая связь во время тренировки: телефон сообщает часам, что идёт сейчас.
    /// sendMessage доходит мгновенно, когда часы рядом; контекст — запасной путь,
    /// если часы были выключены или далеко.
    func sendState(_ payload: [String: Any]) {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.activationState != .activated { s.activate() }
        // План приходит только при изменении — храним последний, чтобы отдать часам,
        // когда они поднялись посреди тренировки или пропустили то сообщение
        if let p = payload["plan"] as? String { lastPlan = p }
        lastState = payload
        if s.isReachable {
            s.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        }
        // Контекст пишется на диск при каждом вызове. Раньше это происходило каждую
        // секунду и вешало приложение. Теперь — только когда поменялся шаг, фаза, пауза или план.
        let key = "\(payload["stepIndex"] ?? "")|\(payload["phase"] ?? "")|\(payload["paused"] ?? "")|\(payload["stepName"] ?? "")|\(payload["planVersion"] ?? "")|\(payload["finished"] ?? "")"
        if key != lastContextKey {
            lastContextKey = key
            // Контекст пишем ЦЕЛИКОМ, а не поверх старого. Раньше ключи накапливались:
            // один раз попавшее «finished: true» (выход из тренировки) оставалось в контексте
            // навсегда и гасило экран на часах посреди следующей тренировки.
            var ctx = payload
            if payload["finished"] == nil { ctx["finished"] = false }
            if let p = lastPlan, ctx["plan"] == nil { ctx["plan"] = p }
            try? s.updateApplicationContext(ctx)
        }
    }

    /// Часы прислали действие — отдаём его странице тренировки.
    var onWatchAction: (([String: Any]) -> Void)?

    /// Последнее отправленное состояние — чтобы ответить часам, когда они
    /// поднялись посреди тренировки и просят «что сейчас».
    private var lastState: [String: Any] = [:]
    private var lastContextKey = ""
    private var lastPlan: String?

    // ПУЛЬС С ЧАСОВ. Копится здесь, в нативной части: страница в кармане спит,
    // а замеры не должны теряться. Страница забирает их на финише тренировки.
    private var hrSamples: [[Double]] = []
    var onHeartRate: ((Double, Double) -> Void)?

    func addHeartRate(_ batch: [[Double]]) {
        DispatchQueue.main.async {
            self.hrSamples.append(contentsOf: batch.filter { $0.count >= 2 })
            if self.hrSamples.count > 8000 { self.hrSamples.removeFirst(self.hrSamples.count - 8000) }
            if let last = batch.last, last.count >= 2 { self.onHeartRate?(last[1], last[0]) }
        }
    }

    /// Замеры с момента since (мс). Вызывать на главном потоке.
    func heartRateSamples(since: Double) -> [[Double]] {
        hrSamples.filter { ($0.first ?? 0) >= since }
    }

    func session(_ s: WCSession, didReceiveMessage message: [String: Any]) {
        if let batch = message["hrBatch"] as? [[Double]] {
            addHeartRate(batch)
            return
        }
        // Тренировка закончена на часах — сегодня напоминание не нужно.
        // Это сообщение будит приложение на телефоне, даже если его не открывали.
        if message["action"] as? String == "trainedToday" {
            DispatchQueue.main.async { ReminderScheduler.shared.trainedToday() }
            return
        }
        if message["action"] as? String == "needState", !lastState.isEmpty {
            var reply = lastState
            if let p = lastPlan { reply["plan"] = p }
            s.sendMessage(reply, replyHandler: nil, errorHandler: nil)
            return
        }
        // Часы просят доступ к аккаунту. Этот вызов будит приложение на телефоне
        // в фоне, даже если человек его не открывал — поэтому логиниться на часах
        // не нужно вовсе.
        if message["action"] as? String == "needToken" {
            Task { await self.issueTokenForWatch() }
            return
        }
        DispatchQueue.main.async { self.onWatchAction?(message) }
    }

    /// Нажатия с часов, сделанные, пока телефон был недоступен, приходят очередью — по порядку.
    /// Раньше их никто не принимал, и нажатие на часах просто пропадало.
    func session(_ s: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        // ПУЛЬС ИЗ ОЧЕРЕДИ. Пока телефон в кармане, часы кладут замеры сюда, а не шлют
        // напрямую. Без этой ветки они долетали до телефона и молча выбрасывались
        // проверкой ниже: у пачки пульса ключа "action" нет.
        if let batch = userInfo["hrBatch"] as? [[Double]] {
            addHeartRate(batch)
            return
        }
        guard userInfo["action"] is String else { return }
        if userInfo["action"] as? String == "trainedToday" {
            DispatchQueue.main.async { ReminderScheduler.shared.trainedToday() }
            return
        }
        DispatchQueue.main.async { self.onWatchAction?(userInfo) }
    }

    func session(_ s: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        if message["action"] as? String == "needToken" {
            Task {
                let t = await self.fetchWatchToken()
                replyHandler(t == nil ? ["ok": false] : ["ok": true, "token": t!])
            }
            return
        }
        DispatchQueue.main.async { self.onWatchAction?(message) }
        replyHandler(["ok": true])
    }

    /// Взять пропуск у сервера, пользуясь cookie, которая уже лежит в приложении.
    /// Работает и когда приложение разбужено в фоне: cookie хранится отдельно от экрана.
    private func fetchWatchToken() async -> String? {
        let store = WKWebsiteDataStore.default().httpCookieStore
        let cookies: [HTTPCookie] = await withCheckedContinuation { c in
            DispatchQueue.main.async { store.getAllCookies { c.resume(returning: $0) } }
        }
        guard let session = cookies.first(where: { $0.name == "session_token" }) else { return nil }

        var req = URLRequest(url: URL(string: "https://turnik.dieza.net/api/watch/token")!)
        req.setValue("session_token=\(session.value)", forHTTPHeaderField: "Cookie")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            return d["token"] as? String
        } catch { return nil }
    }

    private func issueTokenForWatch() async {
        if let t = await fetchWatchToken() { send(token: t) }
    }

    func send(token: String) {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.activationState != .activated { s.activate() }
        // Контекст переживает выключенные часы: приложение возьмёт его при запуске.
        // ПИШЕМ ПОВЕРХ СУЩЕСТВУЮЩЕГО, а не вместо него. Часы просят пропуск ровно
        // в тот момент, когда поднялись посреди тренировки, и запись одного пропуска
        // стирала из контекста идущую тренировку — часы уходили в список.
        var ctx = s.applicationContext
        ctx["token"] = token
        try? s.updateApplicationContext(ctx)
        // А следующее состояние обязано перезаписать контекст целиком, даже если
        // шаг не сменился, — иначе тренировка вернётся в контекст только со сменой шага.
        lastContextKey = ""
        // И сразу пробуем доставить, если часы рядом.
        if s.isReachable || s.isPaired {
            s.transferUserInfo(["token": token])
        }
    }

    /// Связь поднялась — сразу отдаём часам пропуск, не дожидаясь их просьбы.
    /// Достаточно один раз открыть приложение на телефоне, и часы уже с доступом.
    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        guard state == .activated, s.isPaired, s.isWatchAppInstalled else { return }
        Task { await issueTokenForWatch() }
    }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { WCSession.default.activate() }
}

@objc(WatchBridgePlugin)
public class WatchBridgePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "WatchBridgePlugin"
    public let jsName = "WatchBridge"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "sendToken", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "sendState", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "state", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "heartRate", returnType: CAPPluginReturnPromise),
    ]

    @objc func sendToken(_ call: CAPPluginCall) {
        guard let token = call.getString("token"), !token.isEmpty else {
            call.reject("нет пропуска")
            return
        }
        WatchLink.shared.send(token: token)
        call.resolve(["ok": true])
    }

    /// Телефон рассказывает часам, какая тренировка идёт и на каком она шаге.
    @objc func sendState(_ call: CAPPluginCall) {
        var payload: [String: Any] = [:]
        // plan — план тренировки для часов (JSON строкой): по нему часы ведут её сами, пока телефон спит
        for key in ["workoutId", "workoutName", "stepName", "nextName", "phase", "plan"] {
            if let v = call.getString(key) { payload[key] = v }
        }
        for key in ["stepIndex", "totalSteps", "reps", "seconds", "round", "totalRounds", "nextReps", "elapsed", "planVersion", "repsDelta", "nextDelta"] {
            if let v = call.getInt(key) { payload[key] = v }
        }
        for key in ["resting", "paused", "finished", "repsStep", "intro", "weightStep"] {
            if let v = call.getBool(key) { payload[key] = v }
        }
        // Вес отягощения — дробный (2.5 кг), поэтому отдельной строкой, а не в целых.
        // Без него на часах никогда не появлялись килограммы, сколько ни жми «+ кг» на телефоне.
        if let v = call.getDouble("weightKg") { payload["weightKg"] = v }
        if let v = call.getDouble("endsAt") { payload["endsAt"] = v }
        if let v = call.getDouble("startedAt") { payload["startedAt"] = v }
        payload["live"] = true
        payload["at"] = Date().timeIntervalSince1970
        WatchLink.shared.sendState(payload)
        call.resolve(["ok": true])
    }

    /// Пульс с часов за тренировку: { samples: [[мс, удары], …] } начиная с since (мс).
    @objc func heartRate(_ call: CAPPluginCall) {
        let since = call.getDouble("since") ?? 0
        DispatchQueue.main.async {
            let samples = WatchLink.shared.heartRateSamples(since: since)
            call.resolve(["samples": samples])
        }
    }

    override public func load() {
        WatchLink.shared.onHeartRate = { [weak self] bpm, at in
            self?.notifyListeners("watchHeartRate", data: ["bpm": bpm, "at": at])
        }
        // Действия с часов прокидываем в страницу тренировки обычным событием.
        WatchLink.shared.onWatchAction = { [weak self] msg in
            self?.notifyListeners("watchAction", data: msg)
        }
    }

    @objc func state(_ call: CAPPluginCall) {
        guard WCSession.isSupported() else { call.resolve(["supported": false]); return }
        let s = WCSession.default
        call.resolve([
            "supported": true,
            "paired": s.isPaired,
            "appInstalled": s.isWatchAppInstalled,
            "reachable": s.isReachable,
        ])
    }
}
