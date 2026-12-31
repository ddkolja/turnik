import Foundation

/// Похожее упражнение для замены (владелец, 18.12): сначала то, что из того же варианта (подводящее, облегчённое),
/// затем то же движение по названию (31.12: «разные его варианты»), потом та же мышца и тот же вид, ближе по сложности, без снаряда. Другая мышца не предлагается.
public struct SimilarExercise: Equatable, Sendable {
    public let id: String
    public let muscle: String
    public let type: String
    public let difficulty: Int
    public let variantGroup: String?
    public let equipment: [String]
    public let name: String
    public init(id: String, muscle: String, type: String, difficulty: Int, variantGroup: String?, equipment: [String], name: String = "") {
        self.id = id; self.muscle = muscle; self.type = type; self.difficulty = difficulty; self.variantGroup = variantGroup; self.equipment = equipment; self.name = name
    }

    /// Движения, по которым названия считаются вариантами одного («подъём» — не движение: ног и на носки разные).
    private static let stems = ["подтяг", "отжим", "присед", "выпад", "планк", "скручив", "жим", "тяг", "мах", "растяж", "прыж",
                                "выпрыг", "мост", "наклон", "сгибан", "разгибан", "сведен", "разведен", "выход", "складк"]
    static func movements(_ name: String) -> Set<String> {
        let words = name.lowercased().split { !$0.isLetter }
        return Set(stems.filter { s in words.contains { $0.hasPrefix(s) } })
    }

    func score(like ref: SimilarExercise) -> Int {
        guard id != ref.id, muscle == ref.muscle else { return 0 }
        var s = 100
        if let g = variantGroup, !g.isEmpty, g == ref.variantGroup { s += 200 }
        if !Self.movements(name).isDisjoint(with: Self.movements(ref.name)) { s += 150 }
        if type == ref.type { s += 30 }
        s += max(0, 20 - 5 * abs(difficulty - ref.difficulty))
        if equipment.isEmpty { s += 10 }
        return s
    }

    /// Подходящие, лучшие первыми; при равенстве порядок исходного списка.
    public static func rank(_ all: [SimilarExercise], like ref: SimilarExercise) -> [SimilarExercise] {
        all.enumerated().compactMap { i, e in e.score(like: ref) > 0 ? (e, e.score(like: ref), i) : nil }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }.map(\.0)
    }
}
