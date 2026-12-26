import Foundation
import WatchConnectivity
import TurnikEngine

extension Notification.Name {
    static let turnikAuthChanged = Notification.Name("turnik.authChanged")
    /// Часы получили план тренировки с телефона контекстом приложения.
    static let turnikPlanFromPhone = Notification.Name("turnik.planFromPhone")
}

/// Доставка сообщений между iPhone и часами через WatchConnectivity.
final class Link: NSObject, Transport, WCSessionDelegate, @unchecked Sendable {
    var onMessage: (@Sendable (Message) -> Void)?
    var onActivated: (@Sendable () -> Void)?
    #if os(iOS)
    /// Сопряжённые часы: стоит ли на них приложение и на связи ли они; nil — часов нет.
    var watch: (installed: Bool, reachable: Bool)? {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated, WCSession.default.isPaired else { return nil }
        return (WCSession.default.isWatchAppInstalled, WCSession.default.isReachable)
    }
    #endif
    /// Канал зеркальной тренировки (ADR-0004): основной путь во время занятия, WatchConnectivity — запасной.
    var mirror: (@Sendable (Data) -> Void)?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ m: Message) {
        if let d = Wire.pack(m) { mirror?(d) }
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let d = Wire.encode(m)
        if WCSession.default.isReachable { WCSession.default.sendMessage(d, replyHandler: nil, errorHandler: nil) }
        if case .vitals = m { return }          // пульс нужен только свежий: из очереди он приехал бы устаревшим
        WCSession.default.transferUserInfo(d)   // дойдёт и когда связи нет сейчас
    }

    /// Язык интерфейса идёт с телефона на часы контекстом приложения: доставляется последним значением, даже если часы были выключены.
    static func pushLang() {
        #if os(iOS)
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        var ctx: [String: Any] = ["lang": AppLang.code, "base": Net.base.absoluteString]
        ctx["token"] = TokenStore.token ?? ""
        ctx["prefs"] = WorkoutPrefs.context
        if let b = UserDefaults.standard.data(forKey: "body") { ctx["body"] = b }
        if let n = UserDefaults.standard.object(forKey: "sessions8w") as? Int { ctx["sessions8w"] = n }
        // План тренировки кладём в контекст приложения: это единственный канал, который доезжает,
        // даже если часы были закрыты в момент старта (сообщения в такой момент теряются).
        if let p = planProvider?() { ctx["plan"] = p }
        if let j = journalProvider?() { ctx["journal"] = j }
        try? WCSession.default.updateApplicationContext(ctx)
        #endif
    }
    #if os(iOS)
    /// Откуда взять текущий план для контекста (ставит приложение).
    nonisolated(unsafe) static var planProvider: (() -> Data?)?
    nonisolated(unsafe) static var journalProvider: (() -> Data?)?
    #endif
    #if os(watchOS)
    /// Язык, адрес сервера и токен входа с телефона: часы работают без телефона, но под той же учёткой.
    private func apply(_ c: [String: Any]) {
        if let l = c["lang"] as? String { AppLang.code = l }
        if let p = c["prefs"] as? [String: Any] { WorkoutPrefs.apply(p) }
        if let b = c["base"] as? String, !b.isEmpty { UserDefaults.standard.set(b, forKey: "net.base") }
        if let t = c["token"] as? String, t != (TokenStore.token ?? "") {
            TokenStore.token = t.isEmpty ? nil : t
            NotificationCenter.default.post(name: .turnikAuthChanged, object: nil)
        }
        if let b = c["body"] as? Data { UserDefaults.standard.set(b, forKey: "body") }
        if let n = c["sessions8w"] as? Int { UserDefaults.standard.set(n, forKey: "sessions8w") }
        if let p = c["plan"] as? Data {
            NotificationCenter.default.post(name: .turnikPlanFromPhone, object: p)
        }
        if let j = c["journal"] as? Data, let m = Wire.unpack(j) {
            onMessage?(m)
        }
    }
    #endif
    func session(_ s: WCSession, didReceiveApplicationContext c: [String: Any]) {
        #if os(watchOS)
        apply(c)
        #else
        if let p = c["prefs"] as? [String: Any] { WorkoutPrefs.apply(p) }
        #endif
    }

    func session(_ s: WCSession, activationDidCompleteWith st: WCSessionActivationState, error: Error?) {
        #if os(watchOS)
        apply(s.receivedApplicationContext)
        #endif
        Link.pushLang()
        onActivated?()
    }
    func sessionReachabilityDidChange(_ s: WCSession) { if s.isReachable { onActivated?() } }
    func session(_ s: WCSession, didReceiveMessage m: [String: Any]) { if let x = Wire.decode(m) { onMessage?(x) } }
    func session(_ s: WCSession, didReceiveUserInfo m: [String: Any] = [:]) { if let x = Wire.decode(m) { onMessage?(x) } }
    #if os(iOS)
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }
    #endif
}

enum Wire {
    /// Для каналов, где нужны байты: список свойств, а не JSON — в правке плана и в самом плане лежит `Data`.
    static func pack(_ m: Message) -> Data? { try? PropertyListSerialization.data(fromPropertyList: encode(m), format: .binary, options: 0) }
    static func unpack(_ d: Data) -> Message? { ((try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any]).flatMap(decode) }
    static func encode(_ m: Message) -> [String: Any] {
        func ev(_ e: Event) -> [String: Any] {
            var d: [String: Any] = ["id": e.id.uuidString, "w": e.workout.uuidString, "seq": e.seq, "at": e.at.timeIntervalSince1970]
            if let f = e.plan { d["f"] = f }
            switch e.kind {
            case .started: d["k"] = "started"
            case .paused: d["k"] = "paused"
            case .resumed: d["k"] = "resumed"
            case .stepCompleted(let r): d["k"] = "step"; d["reps"] = r
            case .phaseSkipped: d["k"] = "skip"
            case .timeAdjusted(let s): d["k"] = "adj"; d["reps"] = s
            case .stepBack: d["k"] = "back"
            case .restarted: d["k"] = "restart"
            case .resultEdited(let i, let r): d["k"] = "redit"; d["i"] = i; d["reps"] = r
            case .sideRepsSet(let i, let l, let r): d["k"] = "sides"; d["i"] = i; d["reps"] = l; d["r2"] = r
            case .resultRemoved(let i): d["k"] = "rdel"; d["i"] = i
            case .plannedRepsSet(let s, let r): d["k"] = "nreps"; d["i"] = s; d["reps"] = r
            case .planEdited(let ed): d["k"] = "pedit"; d["p"] = (try? JSONEncoder().encode(ed)) ?? Data()
            case .skipped(let r): d["k"] = "skipx"; d["reps"] = r
            case .finished: d["k"] = "finished"
            case .discarded: d["k"] = "discarded"
            case .summaryDismissed: d["k"] = "dismissed"
            case .reopened: d["k"] = "reopened"
            }
            return d
        }
        switch m {
        case .event(let e): return ["t": "event", "e": ev(e)]
        case .snapshot(let s): var d: [String: Any] = ["t": "snap", "status": "\(s.status)", "seq": s.lastSeq]; if let w = s.workout { d["w"] = w.uuidString }; if s.reopened > 0 { d["re"] = s.reopened }; return d
        case .journalRequest(let a): return ["t": "req", "after": a]
        case .journal(let es): return ["t": "journal", "es": es.map(ev)]
        case .plan(let d): return ["t": "plan", "d": d]
        case .vitals(let v): return ["t": "vitals", "w": v.workout.uuidString, "hr": v.heartRate, "avg": v.hrAvg, "max": v.hrMax, "min": v.hrMin, "kcal": v.kcal, "at": v.at.timeIntervalSince1970]
        }
    }
    static func decode(_ d: [String: Any]) -> Message? {
        func ev(_ d: [String: Any]) -> Event? {
            guard let id = (d["id"] as? String).flatMap(UUID.init), let seq = d["seq"] as? Int, let at = d["at"] as? Double, let k = d["k"] as? String else { return nil }
            let kind: EventKind
            switch k {
            case "started": kind = .started
            case "paused": kind = .paused
            case "resumed": kind = .resumed
            case "step": kind = .stepCompleted(reps: d["reps"] as? Int ?? 0)
            case "skip": kind = .phaseSkipped
            case "adj": kind = .timeAdjusted(seconds: d["reps"] as? Int ?? 0)
            case "back": kind = .stepBack
            case "restart": kind = .restarted
            case "redit": kind = .resultEdited(index: d["i"] as? Int ?? -1, reps: d["reps"] as? Int ?? 0)
            case "sides": kind = .sideRepsSet(index: d["i"] as? Int ?? -1, left: d["reps"] as? Int ?? 0, right: d["r2"] as? Int ?? 0)
            case "rdel": kind = .resultRemoved(index: d["i"] as? Int ?? -1)
            case "nreps": kind = .plannedRepsSet(step: d["i"] as? Int ?? -1, reps: d["reps"] as? Int ?? 0)
            case "pedit":
                guard let b = d["p"] as? Data, let ed = try? JSONDecoder().decode(PlanEdit.self, from: b) else { return nil }
                kind = .planEdited(ed)
            case "skipx": kind = .skipped(reps: d["reps"] as? Int ?? 0)
            case "finished": kind = .finished
            case "discarded": kind = .discarded
            case "dismissed": kind = .summaryDismissed
            case "reopened": kind = .reopened
            default: return nil
            }
            return Event(id: id, seq: seq, at: Date(timeIntervalSince1970: at), kind: kind, workout: (d["w"] as? String).flatMap(UUID.init) ?? UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)), plan: d["f"] as? String)
        }
        switch d["t"] as? String {
        case "vitals":
            guard let w = (d["w"] as? String).flatMap(UUID.init) else { return nil }
            return .vitals(Vitals(workout: w, heartRate: d["hr"] as? Int ?? 0, hrAvg: d["avg"] as? Int ?? 0, hrMax: d["max"] as? Int ?? 0,
                                  hrMin: d["min"] as? Int ?? 0, kcal: d["kcal"] as? Int ?? 0,
                                  at: (d["at"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? .distantPast))
        case "event": return (d["e"] as? [String: Any]).flatMap(ev).map(Message.event)
        case "snap":
            let st: Status = ["idle": .idle, "running": .running, "paused": .paused, "finished": .finished, "discarded": .discarded, "closed": .closed][d["status"] as? String ?? ""] ?? .idle
            return .snapshot(Snapshot(status: st, lastSeq: d["seq"] as? Int ?? 0, workout: (d["w"] as? String).flatMap(UUID.init(uuidString:)), reopened: d["re"] as? Int ?? 0))
        case "req": return .journalRequest(afterSeq: d["after"] as? Int ?? 0)
        case "journal": return .journal(((d["es"] as? [[String: Any]]) ?? []).compactMap(ev))
        case "plan": return (d["d"] as? Data).map(Message.plan)
        default: return nil
        }
    }
}
