import Foundation

/// Сообщения между устройствами. Транспорт (WatchConnectivity) только доставляет их.
public enum Message: Sendable, Equatable {
    case event(Event)
    case snapshot(Snapshot)
    case journalRequest(afterSeq: Int)
    case journal([Event])
}

public protocol Transport: AnyObject, Sendable {
    func send(_ m: Message)
}

/// Сеанс HealthKit на этом устройстве (И-1). Реализация — в приложении.
public protocol HealthControl: AnyObject {
    var isAlive: Bool { get }
    func end(save: Bool)
}

/// Тренировка на одном устройстве: журнал + движок + согласование с соседом.
public final class Session: @unchecked Sendable {
    public let workoutId: UUID
    public let plan: [PlanStep]
    public let options: RunOptions
    let journal: Journal
    public var transport: Transport?
    public var health: HealthControl?
    public var now: @Sendable () -> Date = { Date() }

    public init(workoutId: UUID, plan: [PlanStep], options: RunOptions = RunOptions(), journal: Journal) {
        self.workoutId = workoutId; self.plan = plan; self.options = options; self.journal = journal
    }

    public func state() -> WorkoutState { reduce(plan: plan, events: journal.events, now: now(), options: options) }
    public var snapshot: Snapshot { let s = state(); return Snapshot(status: s.status, lastSeq: s.lastSeq) }

    /// Действие человека на этом устройстве: пишем в журнал и сообщаем соседу.
    public func perform(_ kind: EventKind) throws {
        let e = Event(id: kindId(kind) ?? UUID(), seq: journal.nextSeq, at: now(), kind: kind)
        try journal.append(e)
        transport?.send(.event(e))
        transport?.send(.snapshot(snapshot))
        try settle()
    }

    /// Контакт, старт, возврат из фона: сверить себя с соседом и привести всё к одному виду.
    public func settle(remote: Snapshot? = nil) throws {
        for a in reconcile(local: state(), healthSessionAlive: health?.isAlive ?? false, remote: remote) {
            switch a {
            case .apply(let k):
                let e = Event(id: kindId(k) ?? UUID(), seq: journal.nextSeq, at: now(), kind: k)
                if try journal.append(e) { transport?.send(.event(e)) }
            case .endHealthSession(let save): health?.end(save: save)
            case .requestJournal(let after): transport?.send(.journalRequest(afterSeq: after))
            }
        }
    }

    public func receive(_ m: Message) throws {
        switch m {
        case .event(let e): try journal.append(e); try settle()
        case .snapshot(let s): try settle(remote: s)
        case .journalRequest(let after): transport?.send(.journal(journal.events(after: after)))
        case .journal(let es): for e in es { try journal.append(e) }; try settle()
        }
    }

    /// Терминальные события одной тренировки получают один и тот же id на обоих устройствах.
    private func kindId(_ k: EventKind) -> UUID? {
        let code: UInt8
        switch k {
        case .finished: code = 1
        case .discarded: code = 2
        case .summaryDismissed: code = 3
        default: return nil
        }
        var b = workoutId.uuid
        b.15 ^= code
        return UUID(uuid: b)
    }
}
