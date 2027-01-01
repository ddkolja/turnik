import Foundation
import TurnikEngine

/// Записи голоса: одни и те же на телефоне и на часах.
enum VoiceFiles {
    /// «name/ex.m4a» → файл в папке голоса Voice/name.
    static func url(_ rel: String) -> URL? {
        let ns = rel as NSString
        let dir = ns.deletingLastPathComponent
        return Bundle.main.url(forResource: (ns.lastPathComponent as NSString).deletingPathExtension, withExtension: ns.pathExtension,
                               subdirectory: dir.isEmpty ? "Voice" : "Voice/\(dir)")
    }
}

/// Что голос говорит по ходу планки: на максимум — каждые 30 секунд, на заданное время — сколько осталось в середине.
struct HoldVoice {
    /// Последнее названное время.
    private var said = ""

    /// Опоздание тика до двух секунд не мешает.
    mutating func next(state: WorkoutState, plan: [PlanStep], workout: UUID?) -> [String] {
        guard state.phase == .exercise, plan.indices.contains(state.stepIndex) else { return [] }
        let step = plan[state.stepIndex], place = "\(workout?.uuidString ?? "")-\(state.stepIndex)"
        if let left = state.phaseRemaining, !step.countUp {
            if state.phaseElapsed < 3 { said = "" }
            let say = Voice.halfway(step, total: Int((state.phaseElapsed + left).rounded()), remaining: Int(left.rounded(.up)))
            guard !say.isEmpty, said != "\(place)-half" else { return [] }
            said = "\(place)-half"
            return say
        }
        guard step.countUp else { return [] }
        let sec = Int(state.phaseElapsed), mark = sec / 30 * 30
        if sec < 30 { said = ""; return [] }
        guard sec - mark <= 2, said != "\(place)-\(mark)" else { return [] }
        said = "\(place)-\(mark)"
        return Voice.elapsed(step, seconds: mark)
    }
}
