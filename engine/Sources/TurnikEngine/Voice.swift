import Foundation

/// Озвучка шага: список записанных голосом кусков (пути внутри папки голоса), которые играются подряд.
/// Правила перенесены из PlayerClient.tsx (`exerciseAudioSeq`):
///  - название упражнения; у «на каждую сторону» после него «левая» / «правая»;
///  - в разминке и заминке — только название (счёт в ухо мешает);
///  - упражнение по времени: до 30 с — число словом + «секунда/секунды/секунд», дальше ближайшая цельная фраза;
///  - повторы: «на сторону» — запись 1…60, до 30 — число словом + «повтор/повтора/повторов», до 150 — цельная запись, больше — число не озвучиваем.
public enum Voice {
    /// Длительности, для которых есть цельная запись «N секунд».
    static let secsSet = [5, 8, 10, 15, 18, 20, 22, 25, 30, 32, 35, 40, 45, 50, 60, 90, 120]
    /// Упражнения, у которых сторона записана в самом названии («…левая» / «…правая»).
    static let sideVariantIds: Set<String> = ["cmqmmhg3s00080ipcytlao26a"]

    /// Склонение по-русски: 1 → one, 2–4 → few, остальное → many (11–14 — many).
    static func form(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let a = abs(n) % 100, b = a % 10
        if a >= 11 && a <= 14 { return many }
        if b == 1 { return one }
        if (2...4).contains(b) { return few }
        return many
    }

    public static func files(for s: PlanStep) -> [String] {
        guard !s.voiceId.isEmpty else { return [] }
        var out: [String] = []
        let sideVariant = s.side != nil && sideVariantIds.contains(s.voiceId)
        out.append(sideVariant ? "name_side/\(s.voiceId)_\(s.side!.rawValue).m4a" : "name/\(s.voiceId).m4a")
        if let side = s.side, !sideVariant { out.append("word/\(side == .left ? "levaya" : "pravaya").m4a") }
        if s.phase != .main { return out }
        if s.type == .time {
            let d = max(1, s.duration)
            if d <= 30 {
                out.append("numword/\(d).m4a")
                out.append("unit/\(form(d, "sekunda", "sekundy", "sekund")).m4a")
            } else if let near = secsSet.min(by: { abs($0 - d) < abs($1 - d) }) {
                out.append("secs/\(near).m4a")
            }
        } else {
            let r = max(1, s.reps)
            if s.perSide {
                if r <= 60 { out.append("reps_side/\(r).m4a") }
            } else if r <= 30 {
                out.append("numword/\(r).m4a")
                out.append("unit/\(form(r, "povtor", "povtora", "povtorov")).m4a")
            } else if r <= 150 {
                out.append("reps/\(r).m4a")
            }
        }
        return out
    }
}

extension Voice {
    /// Что сказать голосом в этот момент (пусто — молчать). Время, как в старом плеере:
    ///  - заставка первого шага: название в начале; заставка следующих — за 5 с до конца;
    ///  - начало упражнения: название (в приложении — через полсекунды после сигнала);
    ///  - начало отдыха: «отдых»; за 8 с до конца отдыха (у короткого — сразу) — название следующего упражнения.
    public static func cue(phase: StepPhase, stepIndex: Int, plan: [PlanStep], remaining: Int, entering: Bool) -> [String] {
        guard plan.indices.contains(stepIndex) else { return [] }
        let s = plan[stepIndex]
        switch phase {
        case .intro:
            if s.phase == .main { return stepIndex == 0 ? (entering ? files(for: s) : []) : (remaining == 5 ? files(for: s) : []) }
            return remaining == 5 ? files(for: s) : []
        case .exercise:
            return entering ? files(for: s) : []
        case .rest:
            var out: [String] = []
            if entering { out.append("otdyh.mp3") }
            let announceAt = min(8, s.restSec)
            if announceAt > 0, remaining == announceAt, plan.indices.contains(stepIndex + 1) { out += files(for: plan[stepIndex + 1]) }
            return out
        default: return []
        }
    }
}
