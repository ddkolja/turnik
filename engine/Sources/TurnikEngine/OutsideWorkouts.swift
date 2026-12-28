import Foundation

/// Тренировка, записанная не в Turnik (велосипед, бег, плавание…) и прочитанная из «Здоровья».
public struct OutsideWorkout: Sendable, Equatable {
    public let id: UUID
    public let start: Date, end: Date
    /// Время движения, без пауз.
    public let seconds: Int
    /// Силовое занятие: часы часто пишут его поверх занятия в Turnik.
    public let gym: Bool
    public init(id: UUID, start: Date, end: Date, seconds: Int, gym: Bool = false) {
        self.id = id; self.start = start; self.end = end; self.seconds = seconds; self.gym = gym
    }
}

/// Что записать в дневник: без уже отправленных, без тех, что уже записаны в Turnik,
/// а из двух записей одного занятия (часы и, например, Strava) — одну, более длинную.
public func outsideToSave(_ found: [OutsideWorkout], sent: Set<UUID>, taken: [(start: Date, end: Date)]) -> [OutsideWorkout] {
    /// Повтор — записанное уже закрывает половину найденного. Для силовой хватает половины более короткой из двух.
    func same(_ a: (start: Date, end: Date), _ w: OutsideWorkout) -> Bool {
        let common = min(a.end, w.end).timeIntervalSince(max(a.start, w.start))
        let length = w.end.timeIntervalSince(w.start)
        return common > 0 && common * 2 >= (w.gym ? min(a.end.timeIntervalSince(a.start), length) : length)
    }
    var busy = taken + found.filter { sent.contains($0.id) }.map { ($0.start, $0.end) }
    var out: [OutsideWorkout] = []
    for w in found.sorted(by: { ($0.seconds, $1.start) > ($1.seconds, $0.start) }) where !sent.contains(w.id) && w.seconds >= 60 && w.end > w.start {
        guard !busy.contains(where: { same($0, w) }) else { continue }
        busy.append((w.start, w.end)); out.append(w)
    }
    return out.sorted { $0.start < $1.start }
}
