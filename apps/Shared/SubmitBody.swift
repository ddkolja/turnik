import Foundation
import TurnikEngine

/// Тело POST /v1/sync/sessions: итог из движка + журнал событий.
enum SubmitBody {
    static func make(session: Session, state: WorkoutState, workoutId: String?, weights: [Double] = [], phaseNames: (warmup: String, cooldown: String) = ("", ""), kcal: Int = 0, title: String = "", format: String = "") -> Data? {
        let events = session.events
        guard let w = session.currentWorkout,
              let start = events.first(where: { $0.kind == .started })?.at,
              let end = events.last(where: { $0.kind == .finished })?.at else { return nil }
        // Ни одного упражнения основной части не сделано — не пишем (итог так и говорит: «в историю не записано»).
        guard state.results.contains(where: { $0.phase == .main && !$0.skipped }) else { return nil }
        func name(_ k: EventKind) -> String {
            switch k {
            case .started: "started"; case .paused: "paused"; case .resumed: "resumed"; case .stepCompleted: "stepCompleted"; case .phaseSkipped: "phaseSkipped"; case .timeAdjusted: "timeAdjusted"
            case .stepBack: "stepBack"; case .restarted: "restarted"; case .resultEdited: "resultEdited"; case .sideRepsSet: "resultEdited"; case .resultRemoved: "resultRemoved"; case .plannedRepsSet: "plannedRepsSet"; case .planEdited: "planEdited"; case .skipped: "skipped"
            case .finished: "finished"; case .discarded: "discarded"; case .summaryDismissed: "summaryDismissed"; case .reopened: "reopened"
            }
        }
        /// Правки плана и «пропустить» живут в журнале устройства; на сервер их шлём, когда он их принимает (миграция 20261204000003).
        func serverUnknown(_ k: EventKind) -> Bool { if case .planEdited = k { return true }; if case .skipped = k { return true }; if case .restarted = k { return true }; return k == .reopened }
        // Тренировку продолжали: прежний конец для сервера — просто пауза.
        let lastReopen = events.lastIndex { $0.kind == .reopened } ?? -1
        let log = events.enumerated().compactMap { n, e -> (Event, String)? in
            if serverUnknown(e.kind) || (n < lastReopen && e.kind == .summaryDismissed) { return nil }
            return (e, n < lastReopen && e.kind == .finished ? "paused" : name(e.kind))
        }
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        // Упражнения: только основные, подходы одного упражнения — в одну строку.
        var order: [String] = [], reps: [String: [Int]] = [:], names: [String: String] = [:], kg: [String: [Double]] = [:], secs: [String: [Int]] = [:]
        var skippedIds = Set<String>()
        for (n, r) in state.results.enumerated() where r.phase == .main {
            if reps[r.id] == nil { order.append(r.id); names[r.id] = r.name }
            if r.skipped { skippedIds.insert(r.id); continue }   // пропущенный подход в повторы не идёт
            reps[r.id, default: []].append(r.totalReps)   // обе стороны вместе
            secs[r.id, default: []].append(r.seconds)   // фактическое время подхода без пауз
            kg[r.id, default: []].append(n < weights.count ? weights[n] : 0)
        }
        let exercises: [[String: Any]] = order.map { id in
            var d: [String: Any] = ["name": names[id] ?? "", "sets": reps[id]?.count ?? 0, "reps": reps[id] ?? []]
            if let s = secs[id], !s.isEmpty { d["seconds"] = s }
            if let w = kg[id], w.contains(where: { $0 > 0 }) { d["weights"] = w }
            if let ex = session.plan.first(where: { $0.id == id })?.exerciseId, UUID(uuidString: ex) != nil { d["exerciseId"] = ex }
            if skippedIds.contains(id), (reps[id] ?? []).isEmpty { d["skipped"] = true }   // пропущено целиком
            return d
        }
        var body: [String: Any] = [
            "clientKey": w.uuidString, "status": "finished", "startedAt": iso.string(from: start), "finishedAt": iso.string(from: end),
            "durationSec": Int(state.summary.duration), "planVersion": 1, "deviceOrigin": "phone", "exercises": exercises,
            "events": log.map { ["id": $0.0.id.uuidString, "seq": $0.0.seq, "type": $0.1, "at": iso.string(from: $0.0.at)] },
        ]
        if state.reopened > 0 { body["revision"] = state.reopened }   // продолженная заменяет прежнюю запись
        if let workoutId, UUID(uuidString: workoutId) != nil {
            body["workoutId"] = workoutId
            // Тренировка запоминается так, как сделана.
            if let v = doneVersion(base: session.basePlan, state: state, format: format, weights: weights),
               let d = try? JSONEncoder().encode(v), let o = try? JSONSerialization.jsonObject(with: d) { body["version"] = o }
        }
        // Практика (набор разминки, дыхания, распевок…): в историю — с названием набора, опыт — как за практику.
        if let workoutId, workoutId.hasPrefix("routine-") {
            body["kind"] = "practice"
            if !title.isEmpty { body["title"] = String(title.prefix(120)) }
        }
        // Закончили досрочно — опыт дают за пройденную долю основной части.
        let mainTotal = session.plan.filter { $0.phase == .main }.count
        if mainTotal > 0 { body["completion"] = min(1, Double(state.results.filter { $0.phase == .main }.count) / Double(mainTotal)) }
        // Разминка и заминка — одна отметка с названием набора, а не список упражнений.
        let warmDone = state.results.contains { $0.phase == .warmup }, coolDone = state.results.contains { $0.phase == .cooldown }
        body["warmup"] = ["done": warmDone, "name": warmDone ? phaseNames.warmup : ""] as [String: Any]
        body["cooldown"] = ["done": coolDone, "name": coolDone ? phaseNames.cooldown : ""] as [String: Any]
        // В историю идёт то же число калорий, что человек видел на экране. Пульс — только измеренный.
        if kcal > 0 { body["kcal"] = kcal }
        if let v = session.vitals {
            if v.hrAvg >= 30, v.hrMax >= 30, v.hrMin >= 30 { body["hrAvg"] = v.hrAvg; body["hrMax"] = v.hrMax; body["hrMin"] = v.hrMin }
        }
        return try? JSONSerialization.data(withJSONObject: body)
    }
}
