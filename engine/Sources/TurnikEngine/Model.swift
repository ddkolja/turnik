import Foundation

/// Шаг плана. План неизменяемый: версия плана — часть журнала.
public struct PlanStep: Sendable, Equatable {
    public enum Kind: Sendable, Equatable { case reps(Int), seconds(Int) }
    public let id: String
    public let name: String
    public let kind: Kind
    public let restSec: Int

    public init(id: String, name: String, kind: Kind, restSec: Int) {
        self.id = id; self.name = name; self.kind = kind; self.restSec = restSec
    }
}

public enum EventKind: Sendable, Equatable {
    case started, paused, resumed
    case stepCompleted(reps: Int)
    case finished, discarded, summaryDismissed
}

/// Событие журнала. `id` — идемпотентность, `seq` — порядок, нумерует основное устройство.
public struct Event: Sendable, Equatable {
    public let id: UUID
    public let seq: Int
    public let at: Date
    public let kind: EventKind

    public init(id: UUID, seq: Int, at: Date, kind: EventKind) {
        self.id = id; self.seq = seq; self.at = at; self.kind = kind
    }
}

public enum Status: Sendable, Equatable {
    case idle, running, paused
    case finished      // терминальное: показан итог
    case discarded     // терминальное: выход без записи
    case closed        // итог закрыт кнопкой «Готово»
}

public struct WorkoutState: Sendable, Equatable {
    public internal(set) var status: Status = .idle
    public internal(set) var stepIndex = 0
    public internal(set) var completedSteps = 0
    public internal(set) var pausedTotal: TimeInterval = 0
    public internal(set) var activeElapsed: TimeInterval = 0

    /// И-1: сеанс HealthKit жив ⇔ running или paused.
    public var needsHealthSession: Bool { status == .running || status == .paused }
    /// И-5: итог держится, пока человек не нажмёт «Готово».
    public var showsSummary: Bool { status == .finished }
    public var isTerminal: Bool { status == .finished || status == .discarded || status == .closed }
}
