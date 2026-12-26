import Foundation

/// Что одно устройство сообщает другому о тренировке (И-3): статус и версия журнала.
public struct Snapshot: Sendable, Equatable {
    public let status: Status
    public let lastSeq: Int
    /// Какой тренировки снимок. nil — прислало устройство старой сборки.
    public let workout: UUID?
    /// Сколько раз тренировку продолжали после конца: конец, который был до продолжения, её больше не завершает.
    public let reopened: Int
    public init(status: Status, lastSeq: Int, workout: UUID? = nil, reopened: Int = 0) {
        self.status = status; self.lastSeq = lastSeq; self.workout = workout; self.reopened = reopened
    }
}

/// Что устройство обязано сделать у себя.
public enum Action: Sendable, Equatable {
    /// Записать в локальный журнал событие (идемпотентно: у терминальных `id` производный от тренировки).
    case apply(EventKind)
    /// Закрыть сеанс HealthKit: с записью в «Здоровье» (`save`) или без.
    case endHealthSession(save: Bool)
    /// Запросить у основного устройства события после `afterSeq`.
    case requestJournal(afterSeq: Int)
}

/// Чистое правило согласования. Вызывать при каждом контакте, старте и возврате из фона.
///
/// - Терминальное состояние удалённой стороны побеждает: достаточно одного снимка, промежуточные
///   события не нужны (И-3).
/// - Сеанс HealthKit жив только при `running`/`paused`; иначе его закрываем (И-1).
/// - Локальный терминал не воскресает от устаревшего `running` соседа.
public func reconcile(local: WorkoutState, healthSessionAlive: Bool, remote: Snapshot?) -> [Action] {
    var actions: [Action] = []
    var status = local.status

    if let r = remote {
        let remoteTerminal = r.status == .finished || r.status == .discarded || r.status == .closed
        if r.reopened > local.reopened {
            // Там её продолжили: нужны события, а не статус. С начала — у нас уже мог записаться свой конец с тем же номером.
            actions.append(.requestJournal(afterSeq: 0))
        } else if r.reopened < local.reopened {
            // Сосед ещё не знает о продолжении: его «закончена» относится к прошлому концу.
        } else if remoteTerminal && !local.isTerminal {
            switch r.status {
            case .discarded:
                actions.append(.apply(.discarded)); status = .discarded
            default:   // finished или closed: тренировка доведена до конца
                actions.append(.apply(.finished)); status = .finished
                if r.status == .closed { actions.append(.apply(.summaryDismissed)); status = .closed }
            }
        } else if r.status == .closed && local.status == .finished {
            actions.append(.apply(.summaryDismissed)); status = .closed
        } else if !local.isTerminal && r.lastSeq > local.lastSeq {
            actions.append(.requestJournal(afterSeq: local.lastSeq))
        }
    }

    if healthSessionAlive && status != .running && status != .paused {
        actions.append(.endHealthSession(save: status == .finished || status == .closed))
    }
    return actions
}
