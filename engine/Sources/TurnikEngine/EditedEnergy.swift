import Foundation

/// Упражнение в сделанной тренировке: сколько сделано по подходам (повторы, у упражнений на время — секунды) и с каким весом.
public struct DoneExercise: Sendable, Equatable {
    public var name: String, muscle: String?, isTime: Bool, amounts: [Int], weights: [Double]
    public init(name: String, muscle: String? = nil, isTime: Bool, amounts: [Int], weights: [Double] = []) {
        self.name = name; self.muscle = muscle; self.isTime = isTime; self.amounts = amounts; self.weights = weights
    }
}

extension BodyProfile {
    /// Работа сверх отдыха — по тем же формулам, что и во время тренировки без пульса.
    public func kcalForWork(_ x: DoneExercise) -> Double {
        let kg = (self.kg ?? 0) > 20 ? self.kg! : 70
        return x.amounts.enumerated().reduce(0) { sum, a in
            let n = Double(max(0, a.element)), extra = x.weights.indices.contains(a.offset) ? max(0, x.weights[a.offset]) : 0
            if !x.isTime, let one = Calories.kcalPerRep(name: x.name, muscle: x.muscle, bodyKg: kg, extraKg: extra) { return sum + one * n }
            let met = Calories.met(phase: .main, type: x.isTime ? .time : .reps, difficulty: nil, weightKg: extra, bodyKg: kg, resting: false,
                                   paused: false, name: x.name, muscle: x.muscle, isWeighted: extra > 0)
            let seconds = x.isTime ? n : n * Timeline.secondsPerRep(difficulty: nil)
            return sum + max(0, Calories.kcalPerSecond(met: met, bodyKg: kg) - Calories.kcalPerSecond(met: Calories.baseMet, bodyKg: kg)) * seconds
        }
    }

    /// Калории после правки: к записанному прибавляется цена добавленного и вычитается цена убранного,
    /// поэтому посчитанное по пульсу не теряется. Записи о калориях не было — считается заново.
    public func kcalAfterEdit(recorded: Int?, before: [DoneExercise], after: [DoneExercise], secondsBefore: Int, secondsAfter: Int) -> Int {
        let rest = Calories.kcalPerSecond(met: Calories.baseMet, bodyKg: kg)
        let now = after.reduce(0) { $0 + kcalForWork($1) } + rest * Double(secondsAfter)
        guard let recorded, recorded > 0 else { return Int(now.rounded()) }
        let was = before.reduce(0) { $0 + kcalForWork($1) } + rest * Double(secondsBefore)
        return max(0, Int((Double(recorded) + now - was).rounded()))
    }
}
