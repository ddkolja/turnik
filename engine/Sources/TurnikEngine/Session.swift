import Foundation

/// Сообщения между устройствами. Транспорт (WatchConnectivity) только доставляет их.
public enum Message: Sendable, Equatable {
    case event(Event)
    case snapshot(Snapshot)
    case journalRequest(afterSeq: Int)
    case journal([Event])
    /// План тренировки (JSON входа сборки плана): движок его не разбирает, им занимается приложение.
    case plan(Data)
    /// Пульс и калории с часов (на телефоне — для итога и экрана).
    case vitals(Vitals)
}

/// Показатели Health за идущую тренировку. Ноль — измерения нет.
public struct Vitals: Sendable, Equatable, Codable {
    public let workout: UUID
    public let heartRate: Int
    public let hrAvg: Int, hrMax: Int, hrMin: Int
    public let kcal: Int
    /// Когда пульс измерен (а не когда число пришло).
    public let at: Date
    public init(workout: UUID, heartRate: Int, hrAvg: Int, hrMax: Int, hrMin: Int, kcal: Int, at: Date = .distantPast) {
        self.workout = workout; self.heartRate = heartRate; self.hrAvg = hrAvg; self.hrMax = hrMax; self.hrMin = hrMin; self.kcal = kcal; self.at = at
    }
    /// Пульс для экрана: последний известный замер, не пропадает. 0 — только если замера с временем не было.
    public var shownPulse: Int { at == .distantPast ? 0 : heartRate }
    /// Пульс для расчёта калорий: пауза между замерами не должна переключать расчёт на оценку по упражнению.
    /// Пропуск заполняется средним за тренировку (владелец, 25.12.2026). Дольше 10 минут замеров нет — датчика уже нет, считаем по упражнению.
    public func energyPulse(at now: Date) -> Int {
        let age = now.timeIntervalSince(at)
        return age < 60 ? heartRate : age < 600 ? (hrAvg > 0 ? hrAvg : heartRate) : 0
    }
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
    /// План, с которым сессия создана. Правки по ходу занятия живут в журнале — актуальный план в `plan`.
    public let basePlan: [PlanStep]
    public let options: RunOptions
    let journal: Journal
    public var transport: Transport?
    public var health: HealthControl?
    public var now: @Sendable () -> Date = { Date() }
    private var latestVitals: Vitals?
    /// Показатели текущей тренировки; нет — измерений ещё не было.
    public var vitals: Vitals? { latestVitals.flatMap { $0.workout == currentWorkout ? $0 : nil } }

    public init(plan: [PlanStep], options: RunOptions = RunOptions(), journal: Journal) {
        self.basePlan = plan; self.options = options; self.journal = journal
    }

    /// Текущая тренировка — та, что началась последней. События прошлых тренировок состояние не трогают.
    public var currentWorkout: UUID? { journal.current?.workout }
    func currentEvents() -> [Event] { journal.current?.events ?? [] }
    /// События текущей тренировки (для отправки на сервер).
    public var events: [Event] { currentEvents() }

    /// План этой сессии — тот, по которому начата текущая тренировка. Чужой план толкует журнал по-своему:
    /// разминка одной тренировки читалась как основная часть другой и уходила на сервер.
    public var planFits: Bool { fits(basePlan) }
    /// Подходит ли план текущей тренировке. Нет тренировки или отпечатка (старая сборка) — подходит любой.
    public func fits(_ plan: [PlanStep]) -> Bool {
        guard let stamp = currentEvents().first(where: { $0.kind == .started })?.plan else { return true }
        return stamp == planStamp(plan)
    }
    /// Что делать с планом, пришедшим от соседа: поставить сразу или отложить до его «старта».
    /// - Parameter startedHere: текущая тренировка начата на этом устройстве — её план здесь уже верный.
    public func acceptsNow(_ plan: [PlanStep], startedHere: Bool) -> Bool {
        switch state().status {
        case .idle, .closed, .discarded: return true
        case .running, .paused, .finished: return !planFits || (!startedHere && fits(plan))
        }
    }

    /// Актуальный план: правки по ходу занятия и повторы, изменённые человеком, — всё из журнала.
    public var plan: [PlanStep] { state().plan }

    public func state() -> WorkoutState { reduce(plan: basePlan, events: currentEvents(), now: now(), options: options) }
    public var snapshot: Snapshot { let s = state(); return Snapshot(status: s.status, lastSeq: s.lastSeq, workout: currentWorkout, reopened: s.reopened) }

    /// Действие человека на этом устройстве: пишем в журнал и сообщаем соседу.
    public func perform(_ kind: EventKind) throws {
        let w = kind == .started ? UUID() : (currentWorkout ?? UUID())
        let e = Event(id: kindId(kind, w) ?? UUID(), seq: journal.nextSeq, at: now(), kind: kind, workout: w, plan: kind == .started ? planStamp(basePlan) : nil)
        try journal.append(e)
        transport?.send(.event(e))
        transport?.send(.snapshot(snapshot))
        try settle()
    }

    /// Раз в секунду: если план пройден до конца, тренировка завершается сама (на любом устройстве, id общий).
    public func tick() throws {
        let s = state()
        guard s.status == .running, let end = s.planEndedAt, let w = currentWorkout else { return }
        guard planFits else { return }
        let e = Event(id: kindId(.finished, w) ?? UUID(), seq: journal.nextSeq, at: end, kind: .finished, workout: w)
        if try journal.append(e) { transport?.send(.event(e)); transport?.send(.snapshot(snapshot)) }
        try settle()
    }

    /// Контакт, старт, возврат из фона: сверить себя с соседом и привести всё к одному виду.
    public func settle(remote rawRemote: Snapshot? = nil) throws {
        let remote = relevant(rawRemote)
        for a in reconcile(local: state(), healthSessionAlive: health?.isAlive ?? false, remote: remote) {
            switch a {
            case .apply(let k):
                guard let w = currentWorkout else { continue }
                let e = Event(id: kindId(k, w) ?? UUID(), seq: journal.nextSeq, at: now(), kind: k, workout: w)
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
        case .plan: break   // план ставит приложение: сессия создаётся уже с планом
        case .vitals(let v): setVitals(v)
        }
    }

    /// Принять показатели: только своей тренировки; пульс — по самому позднему замеру, калории не убывают
    /// (запоздавший пакет не заменяет новый пульс и не откатывает расход назад).
    public func setVitals(_ v: Vitals) {
        guard v.workout == currentWorkout else { return }
        guard let old = latestVitals, old.workout == v.workout else { latestVitals = v; return }
        let p = old.at > v.at ? old : v
        latestVitals = Vitals(workout: v.workout, heartRate: p.heartRate, hrAvg: p.hrAvg, hrMax: p.hrMax, hrMin: p.hrMin, kcal: max(old.kcal, v.kcal), at: p.at)
    }

    /// Снимок соседа учитывается, только если он про нашу тренировку. Раньше сравнивался один статус, и «закрыта» от
    /// прежней тренировки часов завершала новую, только что начатую на телефоне (тренировка пропадала).
    private func relevant(_ r: Snapshot?) -> Snapshot? {
        guard let r else { return nil }
        guard let mine = currentWorkout else { return r }
        if let rw = r.workout { return rw == mine ? r : nil }
        // Старая сборка: id нет. Сосед, не видевший даже начала нашей тренировки, говорит не о ней.
        let startSeq = journal.events.first { $0.kind == .started && $0.workout == mine }?.seq ?? 0
        return r.lastSeq >= startSeq ? r : nil
    }

    /// Терминальные события одной тренировки получают один и тот же id на обоих устройствах.
    private func kindId(_ k: EventKind, _ workoutId: UUID) -> UUID? {
        let code: UInt8
        switch k {
        case .finished: code = 1
        case .discarded: code = 2
        case .summaryDismissed: code = 3
        default: return nil
        }
        var b = workoutId.uuid
        b.15 ^= code
        b.14 ^= UInt8(truncatingIfNeeded: currentEvents().count { $0.kind == .reopened })   // конец после продолжения — другое событие
        return UUID(uuid: b)
    }
}
