import Foundation

/// Озвучка шага: список записанных голосом кусков (пути внутри папки голоса), которые играются подряд.
/// Правила перенесены из PlayerClient.tsx (`exerciseAudioSeq`):
///  - название упражнения; у «на каждую сторону» после него «левая» / «правая»;
///  - в разминке и заминке — только название (счёт в ухо мешает);
///  - упражнение по времени: число + «секунда/секунды/секунд» («двадцать одна секунда»);
///  - повторы: число + «повтор/повтора/повторов», у «на каждую сторону» ещё эти слова;
///  - число складывается из записей: 1…100 и сотни до 1000 («триста» + «двадцать пять»); 2000 и больше не озвучиваем.
public enum Voice {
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

    /// Записи числа подряд: 1300 → «тысяча», «триста». `feminine` — для секунд: «одна», «две».
    static func number(_ n: Int, feminine: Bool = false) -> [String] {
        guard (1..<2000).contains(n) else { return [] }
        var out: [String] = [], rest = n
        if rest >= 1000 { out.append("num/1000.m4a"); rest -= 1000 }
        if rest > 100 { out.append("num/\(rest / 100 * 100).m4a"); rest %= 100 }
        if rest > 0 {
            let last = rest % 10, own = feminine && (last == 1 || last == 2) && rest != 11 && rest != 12
            out.append("\(own ? "numsec" : "num")/\(rest).m4a")
        }
        return out
    }

    public static func files(for s: PlanStep) -> [String] {
        guard !s.voiceId.isEmpty else { return [] }
        var out: [String] = []
        let sideVariant = s.side != nil && sideVariantIds.contains(s.voiceId)
        out.append(sideVariant ? "name_side/\(s.voiceId)_\(s.side!.rawValue).m4a" : "name/\(s.voiceId).m4a")
        if let side = s.side, !sideVariant { out.append("word/\(side == .left ? "levaya" : "pravaya").m4a") }
        if s.phase != .main { return out }
        // «На максимум»: числа в плане нет, человек впишет сам — говорим только название.
        if s.type == .reps, s.toMax || s.amrap || s.noPlannedReps { return out }
        if s.isSum { return out }     // «Сумма»: сколько сделает, столько и впишет
        if s.countUp { return out }   // бег: сколько выйдет, столько и выйдет
        if s.type == .time {
            let d = max(1, s.duration), n = number(d, feminine: true)
            if !n.isEmpty { out += n + ["unit/\(form(d, "sekunda", "sekundy", "sekund")).m4a"] }
        } else {
            let r = max(1, s.reps), n = number(r)
            // Лесенка — только число: «Отжимания на брусьях, тридцать» (владелец, 31.12.2026).
            if !n.isEmpty { out += n + (s.isLadder ? [] : ["unit/\(form(r, "povtor", "povtora", "povtorov")).m4a"]) }
            if s.perSide, s.side == nil, !n.isEmpty { out.append("unit/na-storonu.m4a") }
        }
        return out
    }
}

extension Voice {
    /// Планка с заданным временем: в середине голос называет, сколько секунд осталось («тридцать секунд»), без слова «половина»
    /// (владелец, 01.01.2027). `total` — время подхода с учётом «±». Короче 30 секунд молчит.
    public static func halfway(_ s: PlanStep, total: Int, remaining: Int) -> [String] {
        guard s.type == .time, !s.countUp, s.phase == .main, total >= 30, remaining == total / 2 else { return [] }
        let n = number(remaining, feminine: true)
        return n.isEmpty ? [] : n + ["unit/\(form(remaining, "sekunda", "sekundy", "sekund")).m4a"]
    }

    /// Номер круга, который начнётся после этого отдыха; nil — круг тот же.
    static func nextRound(_ plan: [PlanStep], after i: Int) -> Int? {
        guard plan.indices.contains(i), plan.indices.contains(i + 1) else { return nil }
        let a = plan[i], b = plan[i + 1]
        return a.phase == .main && b.phase == .main && !b.bySets && !b.isSum && b.setIndex > a.setIndex ? b.setIndex : nil
    }

    /// Планка на максимум: секундомер идёт вверх, каждые 30 секунд голос называет время (владелец, 31.12.2026).
    public static func elapsed(_ s: PlanStep, seconds: Int) -> [String] {
        guard s.toMax, s.countUp, s.type == .time, s.phase == .main, seconds > 0, seconds % 30 == 0 else { return [] }
        let n = number(seconds, feminine: true)
        return n.isEmpty ? [] : n + ["unit/\(form(seconds, "sekunda", "sekundy", "sekund")).m4a"]
    }

    /// Что сказать голосом в этот момент (пусто — молчать). Время, как в старом плеере:
    ///  - заставка первого шага: название в начале; заставка следующих — за 5 с до конца;
    ///  - начало упражнения: название (в приложении — через полсекунды после сигнала);
    ///  - начало большого отдыха между кругами: «круг два»; слово «отдых» не говорится (владелец, 31.12.2026);
    ///  - за 8 с до конца отдыха (у короткого — сразу) — название следующего упражнения.
    public static func cue(phase: StepPhase, stepIndex: Int, plan: [PlanStep], remaining: Int, entering: Bool, repeats: Bool = false) -> [String] {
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
            if entering, !repeats, let r = nextRound(plan, after: stepIndex) { out += ["word/krug.m4a"] + number(r) }
            let announceAt = min(8, s.restSec)
            let next = repeats ? stepIndex : stepIndex + 1   // объём ещё не закрыт — дальше то же упражнение
            if announceAt > 0, remaining == announceAt, plan.indices.contains(next) { out += files(for: plan[next]) }
            return out
        default: return []
        }
    }
}

/// Кто уже назван: название звучит один раз на упражнение, но каждое упражнение названо.
/// Состояние общее на приложение, поэтому номер шага хранится вместе с тренировкой.
public struct SpokenNames: Sendable {
    private var announced = "", lastPhrase = "", workout = ""
    private var lastAt: TimeInterval = -.infinity
    private var spoken: Set<String> = []
    public init() {}

    /// `files` — что сказать сейчас; `named` — упражнение уже названо, фраз-подсказок поверх не нужно.
    public mutating func next(workout w: String, phase: StepPhase, stepIndex: Int, plan: [PlanStep], remaining: Int,
                              entering: Bool, byHand: Bool, repeats: Bool = false, now: TimeInterval) -> (files: [String], named: Bool) {
        var say = Voice.cue(phase: phase, stepIndex: stepIndex, plan: plan, remaining: remaining, entering: entering, repeats: repeats)
        let key = { (i: Int) in "\(w)-\(i)" }
        var named = false
        // Назвали на заставке или в конце отдыха — на старте упражнения только сигнал.
        if phase == .exercise, entering, key(stepIndex) == announced { say = []; named = true }
        if phase == .intro, !say.isEmpty { announced = key(stepIndex) }
        if phase == .rest, plan.indices.contains(stepIndex), plan[stepIndex].restSec > 0, remaining == min(8, plan[stepIndex].restSec) {
            announced = key(repeats ? stepIndex : stepIndex + 1)
        }
        // Одну и ту же фразу подряд не повторяем, даже если состояние пришло повторно.
        let phrase = say.joined(separator: "|")
        if !phrase.isEmpty {
            if workout != w { spoken.removeAll(); workout = w }
            let once = "\(stepIndex)|\(phase)|\(phrase)"
            if spoken.contains(once) || (phrase == lastPhrase && now - lastAt < 30) {
                say = []; named = true
            } else {
                spoken.insert(once); lastPhrase = phrase; lastAt = now
            }
        }
        return (say, named)
    }
}
