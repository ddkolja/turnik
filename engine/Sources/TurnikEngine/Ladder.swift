/// Лесенка: подходы одного упражнения с разными числами по порядку — «2, 4, 6, 8, 10, 8, 6, 4, 2».
public struct Ladder: Equatable, Sendable {
    public var from, to, step: Int
    /// Дошёл до конца — обратно теми же ступенями.
    public var back: Bool
    public init(from: Int, to: Int, step: Int = 1, back: Bool = false) { self.from = from; self.to = to; self.step = step; self.back = back }

    /// Последняя ступень — всегда `to`, даже если шаг до неё ровно не делится.
    public var reps: [Int] {
        let a = max(1, from), b = max(1, to), s = max(1, step)
        var up = Array(stride(from: a, to: b, by: b >= a ? s : -s))
        up.append(b)
        return back ? up + up.dropLast().reversed() : up
    }

    /// Правило, по которому построены эти числа; nil — ступени расставлены вручную.
    public init?(_ reps: [Int]) {
        guard reps.count > 1, let first = reps.first else { return nil }
        let step = abs(reps[1] - first)
        guard step > 0 else { return nil }
        let top = reps[1] > first ? reps.max()! : reps.min()!
        for back in [false, true] {
            let l = Ladder(from: first, to: top, step: step, back: back)
            if l.reps == reps { self = l; return }
        }
        return nil
    }
}
