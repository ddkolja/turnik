import Foundation

/// Телефон разбудил часы под тренировку: сеанс HealthKit уже поднят, а события ещё в пути.
/// Без этой отсрочки правило «нет идущей тренировки — закрыть сеанс» гасило часы сразу после запуска.
public struct PhoneStartGrace: Sendable {
    let since: Date
    /// Какая тренировка была на часах в момент просьбы.
    let before: UUID?
    public init(since: Date, before: UUID?) { self.since = since; self.before = before }
    public func holds(current: UUID?, now: Date) -> Bool { current == before && now.timeIntervalSince(since) < 120 }
}
