import Foundation

/// Тренировка, записанная не в Turnik (велосипед, бег, плавание…) и прочитанная из «Здоровья».
public struct OutsideWorkout: Sendable, Equatable {
    public let id: UUID
    public let start: Date, end: Date
    /// Время движения, без пауз.
    public let seconds: Int
    public init(id: UUID, start: Date, end: Date, seconds: Int) { self.id = id; self.start = start; self.end = end; self.seconds = seconds }
}

/// Что записать в дневник: без уже отправленных, без совпавших по времени с записями Turnik,
/// а из двух записей одного занятия (часы и, например, Strava) — одну, более длинную.
public func outsideToSave(_ found: [OutsideWorkout], sent: Set<UUID>, taken: [(start: Date, end: Date)]) -> [OutsideWorkout] {
    func same(_ a: (start: Date, end: Date), _ b: (start: Date, end: Date)) -> Bool {
        let common = min(a.end, b.end).timeIntervalSince(max(a.start, b.start))
        return common > 0 && common * 2 >= min(a.end.timeIntervalSince(a.start), b.end.timeIntervalSince(b.start))
    }
    var busy = taken + found.filter { sent.contains($0.id) }.map { ($0.start, $0.end) }
    var out: [OutsideWorkout] = []
    for w in found.sorted(by: { ($0.seconds, $1.start) > ($1.seconds, $0.start) }) where !sent.contains(w.id) && w.seconds >= 60 && w.end > w.start {
        guard !busy.contains(where: { same($0, (w.start, w.end)) }) else { continue }
        busy.append((w.start, w.end)); out.append(w)
    }
    return out.sorted { $0.start < $1.start }
}
