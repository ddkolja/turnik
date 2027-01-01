#if os(iOS)
import Foundation
import TurnikEngine

/// «Сумма», отложенная на другой день: сделано 700 из 1000, осталось 300 (владелец, 31.12.2026: записать или продолжить — на выбор).
/// Хранится в телефоне, у каждой учётки своё.
struct SumCarry: Codable, Identifiable, Equatable {
    var spec: ExerciseSpec
    var goal: Int, done: Int      // у упражнения на каждую сторону — на одну сторону
    var id: String { spec.id }
    var left: Int { max(0, goal - done) }

    private static var key: String { "turnik.sum.carry.\(TokenStore.account ?? "")" }
    static func all() -> [SumCarry] { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([SumCarry].self, from: $0) } ?? [] }
    static func write(_ v: [SumCarry]) { UserDefaults.standard.set(try? JSONEncoder().encode(v), forKey: key) }

    /// Итог «Суммы»: по каждому упражнению — сколько было задумано и сделано вместе с прошлыми днями.
    @MainActor static func result(_ m: Model) -> [SumCarry] {
        guard let input = m.planInput, input.formatCode == "VOLUME" else { return [] }
        return sumLeft(m.state).compactMap { s in
            guard let it = input.main.first(where: { $0.exercise.id == s.exerciseId }) else { return nil }
            let before = it.doneBefore ?? 0
            return SumCarry(spec: it.exercise, goal: s.goal / s.sides + before, done: s.done / s.sides + before)
        }
    }

    /// Остаток этих упражнений заменяет прежний; набранное до конца уходит из списка.
    static func save(_ r: [SumCarry]) {
        let ids = Set(r.map(\.id))
        write(all().filter { !ids.contains($0.id) } + r.filter { $0.left > 0 })
    }

    static func line(_ r: [SumCarry]) -> String { r.map { "\($0.spec.nameRu.lowercased()) \($0.left)" }.joined(separator: ", ") }
}
#endif
