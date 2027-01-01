import SwiftUI
import HealthKit
import TurnikEngine
#if os(watchOS)
import WatchConnectivity
#endif

/// Сеанс HealthKit. Пока — флаг, чтобы видеть правило И-1; настоящий HKWorkoutSession подключается следующим шагом.
class HealthFlag: NSObject, HealthControl {
    var alive = false
    /// Запустить настоящий сеанс (часы — основной, телефон — зеркальный). Базовый — только флаг.
    func start() {}
    var lastEnd: String = "—"
    /// Телефон: идёт ли сеанс тренировки на часах (зеркало); nil — часы ещё не сообщали.
    var watchSession: Bool? { nil }
    var closedWorkout: UUID?
    /// Настоящее состояние HKWorkoutSession (для проверки в эмуляторе и на устройстве).
    var real = tr("нет")
    var current: () -> UUID? = { nil }
    /// Часы: показатели из HKLiveWorkoutBuilder (последний пульс, средний, макс., мин., ккал, когда пульс измерен).
    var onVitals: ((_ hr: Int, _ avg: Int, _ max: Int, _ min: Int, _ kcal: Int, _ at: Date) -> Void)?
    /// Отсрочка после запуска с телефона (только часы).
    var grace: PhoneStartGrace?
    var isAlive: Bool { alive && !(grace?.holds(current: current(), now: Date()) ?? false) }
    /// Показатели напрямую по каналу зеркальной тренировки: часы шлют, телефон принимает.
    func sendRemote(_ data: Data) {}
    var onRemote: ((Data) -> Void)?
    var onLinked: (() -> Void)?
    /// Часы ведут сеанс: пауза тренировки — пауза сеанса.
    func setPaused(_ paused: Bool) {}
    /// Телефон: открыть приложение на часах.
    func wake() {}
    /// Замеры пульса пропали: поднять сеанс и связь заново, не трогая тренировку.
    func retry() {}
    func end(save: Bool) { alive = false; closedWorkout = current(); lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи") }
}

/// Какую тренировку показать в карточке перед стартом.
struct CardTarget: Identifiable, Equatable {
    let id: String
    let title: String
}

@MainActor
final class Model: ObservableObject {
    @Published var state = WorkoutState()
    /// Пауза поставлена сама: долго не было нажатия. Экран паузы объясняет это; со снятием паузы пропадает.
    @Published var idlePaused = false
    @Published var healthText = tr("нет")
    @Published var planTitle = ""
    /// Идущая тренировка свёрнута: человек в каталоге, плеер ждёт (карточка «Продолжить»). Журнал и таймеры не трогаются.
    @Published var minimized = false
    /// Последняя озвученная фраза (имена файлов) — отладочная строка и проверка в эмуляторе.
    @Published var voiceNote = ""
    /// Тренировка, для которой открыта карточка перед стартом (только телефон; на часах не используется).
    @Published var cardTarget: CardTarget?
    @Published var submitNote = ""
    /// Сколько тренировок ещё не дошло до сервера.
    @Published var unsent = 0
    /// Последняя попытка отправить эти тренировки не удалась.
    @Published private var submitFailed = Set<UUID>()
    /// Что с результатом идущей (только что законченной) тренировки.
    /// Продолженная тренировка отправляется ещё раз, поэтому отметка «ушло» у каждого продолжения своя.
    private static func sentKey(_ w: UUID, _ reopened: Int) -> String { "submitted.\(w)" + (reopened > 0 ? ".r\(reopened)" : "") }
    enum SubmitState { case sending, saved, onDeviceOnly, rejected }
    var submitState: SubmitState {
        guard let w = session.currentWorkout else { return .sending }
        if UserDefaults.standard.bool(forKey: Self.sentKey(w, state.reopened)) { return .saved }
        if Outbox.isRejected(w) { return .rejected }
        return submitFailed.contains(w) || Connection.shared.offline ? .onDeviceOnly : .sending
    }
    /// Старт без связи ждёт согласия человека.
    struct OfflineStart { let plan: Data; let title: String; let retry: @MainActor () async -> Void }
    @Published var offlineStart: OfflineStart?

    /// Начать тренировку по плану. Нет связи — сначала предупредить; `retry` запускает старт заново, с сервера.
    @MainActor
    func launch(_ plan: Data, title: String, retry: @escaping @MainActor () async -> Void) throws {
        // Одна тренировка за раз (владелец, 24.12.2026): свёрнутую можно оставить, начать другую — нельзя.
        if state0Active {
            #if os(iOS)
            askFinishFirst()
            #endif
            return
        }
        guard Connection.shared.offline else { return try begin(plan, title: title) }
        offlineStart = OfflineStart(plan: plan, title: title, retry: retry)
        #if os(iOS)
        askOffline()
        #endif
    }

    @MainActor
    func begin(_ plan: Data, title: String) throws {
        offlineStart = nil
        guard !state0Active else { return }
        planTitle = title
        guard install(planData: plan, broadcast: true) else {
            throw NSError(domain: "turnik", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("план не разобран")])
        }
        heldPlan = nil
        cardTarget = nil
        act(.started)
        UserDefaults.standard.set(session.currentWorkout?.uuidString, forKey: "startedHere")
    }

    #if os(iOS)
    private var topController: UIViewController? {
        var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    @MainActor
    private func askFinishFirst() {
        let alert = UIAlertController(title: tr("Тренировка уже идёт"), message: tr("Сначала закончите её, потом начинайте другую."), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: tr("Вернуться к ней"), style: .default) { [weak self] _ in
            Task { @MainActor in self?.cardTarget = nil; self?.minimized = false }
        })
        alert.addAction(UIAlertAction(title: tr("Отмена"), style: .cancel))
        topController?.present(alert, animated: true)
    }

    /// Системное окно поверх всего, что открыто: стартуют и из карточки, и из списков в листах.
    @MainActor
    private func askOffline() {
        guard let ask = offlineStart, let top = topController else { return }
        let alert = UIAlertController(
            title: tr("Нет связи с сервером"),
            message: tr("Тренироваться можно, но пока связи нет, тренировка хранится только на этом телефоне. Если с ним что-то случится или вы удалите приложение, она пропадёт.\nКогда сеть появится, откройте Turnik, и всё отправится."),
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: tr("Проверить связь"), style: .default) { [weak self] _ in
            Task { @MainActor in self?.offlineStart = nil; await Connection.shared.check(); await ask.retry() }
        })
        alert.addAction(UIAlertAction(title: tr("Тренироваться без сети"), style: .default) { [weak self] _ in
            Task { @MainActor in try? self?.begin(ask.plan, title: ask.title) }
        })
        alert.addAction(UIAlertAction(title: tr("Отмена"), style: .cancel) { [weak self] _ in
            Task { @MainActor in self?.offlineStart = nil }
        })
        top.present(alert, animated: true)
    }
    #endif
    /// Диагностика приёма плана (видна на экране): что пришло и разобралось ли.
    @Published var planNote = tr("план: свой")
    /// Повторы текущего упражнения (правятся «−/+» или колесом; уходят в событие «сделал»).
    @Published var reps = 0
    /// Правая сторона, если она отличается от левой (`reps`); nil — поровну.
    @Published private(set) var rightReps: Int?
    /// Калории из HealthKit; 0 — измерения нет, на экране прочерк (цифру не выдумываем).
    @Published var kcal = 0
    /// Пульс сейчас; 0 — измерения нет.
    @Published var heartRate = 0
    /// Пульс до первого замера в тренировке: последний из «Здоровья» (часы меряют и вне тренировки). Только для экрана.
    @Published private var earlierPulse = 0
    private var earlierPulseAsked = Date.distantPast
    /// Что показывать: всегда число, без прочерков (владелец, 25 и 26.12.2026).
    var screenPulse: Int { heartRate > 0 ? heartRate : earlierPulse }
    private func loadEarlierPulse() {
        guard heartRate == 0, state.status == .running || state.status == .paused, Date().timeIntervalSince(earlierPulseAsked) > 10 else { return }
        earlierPulseAsked = Date()
        Task { @MainActor in
            let day = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-86400), end: nil)
            let q = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: day)], sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
            guard let last = try? await q.result(for: HKHealthStore()).first else { return }
            earlierPulse = Int(last.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded())
        }
    }
    /// Три статуса часов (P-352); nil — часов нет или это сами часы.
    var watchStatus: WatchStatus?
    private var lastVitalsSend = Date.distantPast
    /// Полная длина текущего отдыха или заставки — для дуги.
    private(set) var restTotal = 0
    /// Вес отягощения, кг: запоминается по упражнению между тренировками (как в старом плеере).
    private var exerciseWeights: [String: Double] = (UserDefaults.standard.dictionary(forKey: "exerciseWeights") as? [String: Double]) ?? [:]
    /// Вес на каждый записанный результат (по порядку `state.results`) — уходит на сервер.
    private(set) var resultWeights: [Double] = []
    private var weightsWorkout: UUID?
    private var phaseKey = ""
    private(set) var session: Session
    private(set) var planInput: PlanInput?
    /// Названия выбранных разминки и заминки (из плана): в записи тренировки они идут одной отметкой.
    private(set) var phaseNames: (warmup: String, cooldown: String) = ("", "")
    private static func phaseNames(_ d: Data) -> (warmup: String, cooldown: String) {
        let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        return (o?["warmupName"] as? String ?? "", o?["cooldownName"] as? String ?? "")
    }
    private var planData: Data?
    /// Тип голоса набора распевок (из плана): от него стартовая нота рояля. У тренировок пусто.
    private(set) var vocalVoice: String?
    private static func vocalVoice(_ d: Data) -> String? { ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["vocalVoice"] as? String }
    let link = Link()
    let health: HealthFlag = PlatformHealth()
    private let journal: Journal
    /// Через сколько без событий тренировка считается брошенной (в старом приложении — 5 часов).
    static let staleAfter: TimeInterval = 5 * 3600
    /// При запуске найдена давно брошенная тренировка: карточка «Продолжить» предлагает ещё «Записать» и «Удалить».
    @Published var staleOnLaunch = false
    private var state0Active: Bool { let s = session.state().status; return s != .idle && s != .closed && s != .discarded && s != .finished }
    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var timer: Timer?

    init() {
        #if os(iOS)
        defer { Self.live = self }
        #endif
        journal = Journal.open(url: docs.appendingPathComponent("journal.jsonl"))
        if let d = try? Data(contentsOf: docs.appendingPathComponent("plan.json")), let input = try? JSONDecoder().decode(PlanInput.self, from: d) {
            planInput = input
            planData = d
            phaseNames = Model.phaseNames(d)
            vocalVoice = Model.vocalVoice(d)
            session = Session(plan: buildPlan(input), options: Model.options(for: input), journal: journal)
        } else {
            session = Session(plan: Model.samplePlan(), journal: journal)
        }
        wire()
        restoreVitals()
        #if os(iOS)
        Cues.shared.watchSpeaks = { [weak self] in
            guard let self, WorkoutPrefs.bool(WorkoutPrefs.voiceOnWatch) else { return false }
            return self.link.watch?.reachable == true || self.watchRunningWorkout
        }
        Cues.shared.onSpeak = { [weak self] (f: [String]) in Task { @MainActor in self?.voiceNote = f.joined(separator: " ") } }
        #endif
        #if os(watchOS)
        WatchCues.shared.onPlay = { [weak self] (t: String) in Task { @MainActor in self?.voiceNote = t } }
        #endif
        // Тренировку бросили на часы: не втаскивать человека в плеер, а показать «Продолжить / Записать / Удалить» в каталоге.
        if state0Active, let last = session.events.last?.at, Date().timeIntervalSince(last) > Model.staleAfter { minimized = true; staleOnLaunch = true }
        link.onMessage = { [weak self] m in Task { @MainActor in self?.receive(m) } }
        link.onActivated = { [weak self] in Task { @MainActor in
            guard let s = self else { return }
            // План мог потеряться, пока второе устройство было закрыто: повторяем при каждом контакте.
            #if os(iOS)
            if let d = s.planData { s.link.send(.plan(d)) }
            s.catchUpWatch()
            #endif
            s.link.send(.snapshot(s.session.snapshot)); try? s.session.settle(); s.refresh() } }
        link.start()
        #if os(iOS)
        Link.planProvider = { [weak self] in self?.planData }
        Link.journalProvider = { [weak self] in
            guard let s = self, !s.session.events.isEmpty else { return nil }
            return Wire.pack(.journal(s.session.events))
        }
        #endif
        NotificationCenter.default.addObserver(forName: .turnikBackOnline, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                #if os(iOS)
                Publisher.shared.flush(now: true)
                #endif
                self?.retrySubmit()
            }
        }
        #if os(watchOS)
        NotificationCenter.default.addObserver(forName: .turnikPlanFromPhone, object: nil, queue: .main) { [weak self] n in
            guard let d = n.object as? Data else { return }
            Task { @MainActor in
                _ = self?.takePlan(d)
            }
        }
        #endif
        // Настройку переключили по ходу — идущая тренировка узнаёт об этом из журнала (и часы тоже).
        NotificationCenter.default.addObserver(forName: .turnikPrefChanged, object: nil, queue: .main) { [weak self] n in
            guard let key = n.object as? String else { return }
            Task { @MainActor in
                guard let s = self else { return }
                if s.state.status == .running || s.state.status == .paused, let e = WorkoutPrefs.edit(key) { s.act(.planEdited(e)) } else { s.refresh() }
            }
        }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
    }

    /// Правила таймеров: формат тренировки плюс личные настройки («Авто-отдых по таймеру», «Адаптивное время»).
    static func options(for input: PlanInput) -> RunOptions {
        var o = input.runOptions
        o.autoRest = UserDefaults.standard.bool(forKey: "autoRest")
        o.adaptiveTime = UserDefaults.standard.object(forKey: "adaptiveTime") as? Bool ?? true
        PaceStore.options(into: &o)   // уровень, вес, частота занятий и темп прошлых занятий — с устройства, без сети
        return o
    }

    private func wire() {
        health.current = { [weak self] in self?.session.currentWorkout }
        health.onRemote = { [weak self] d in Task { @MainActor in
            guard let m = Wire.unpack(d) else { return }
            self?.receive(m)
        } }
        nonisolated(unsafe) let mirrorHealth = health
        link.mirror = { d in mirrorHealth.sendRemote(d) }
        // Зеркало установилось: обменяться всем, что есть.
        health.onLinked = { [weak self] in Task { @MainActor in
            guard let s = self else { return }
            #if os(iOS)
            if let d = s.planData { s.link.send(.plan(d)) }
            s.catchUpWatch()
            #else
            s.link.send(.snapshot(s.session.snapshot))
            #endif
        } }
        health.onVitals = { [weak self] hr, avg, mx, mn, kcal, at in Task { @MainActor in self?.gotVitals(hr, avg, mx, mn, kcal, at) } }
        session.transport = link
        session.health = health
    }

    /// Свои показатели (часы): хранить, показывать, не чаще раза в 3 с слать телефону.
    #if DEBUG
    /// Только отладочная сборка: подставить показатели, как будто их прислали часы (эмулятор часов Health не даёт).
    func debugInjectVitals() { gotVitals(140, 128, 171, 82, 96, Date()) }
    #endif

    /// Когда в последний раз пришли показатели от часов: пока они идут, чтение «Здоровья» на телефоне их не перебивает.
    private var lastRemoteVitals = Date.distantPast
    private var pulseLogged = Date.distantPast
    /// Замеры в `diag.log`, раз в 5 с: по ним сверяются часы, телефон и «Здоровье» (T-35).
    private func logPulse(_ source: String, _ v: Vitals) {
        guard Date().timeIntervalSince(pulseLogged) >= 5 else { return }
        pulseLogged = Date()
        Diag.log("pulse \(source) bpm=\(v.heartRate) measured=\(ISO8601DateFormatter.string(from: v.at, timeZone: .current, formatOptions: [.withTime, .withColonSeparatorInTime])) age=\(Int(Date().timeIntervalSince(v.at)))")
    }
    /// Часы разбудил телефон под тренировку, а план ещё не доехал: показываем экран ожидания, а не каталог.
    @Published var awaitingPhone = false
    /// Идёт ли тренировка на часах: свежие показатели приходят только от живого сеанса HealthKit на часах.
    /// Идёт тренировка, часы есть, а нового замера нет дольше полминуты.
    var pulseLost: Bool {
        guard state.status == .running || state.status == .paused, Date().timeIntervalSince(startedAt ?? Date()) > 30 else { return false }
        #if os(iOS)
        guard link.watch?.installed == true else { return false }   // часов нет — не надоедаем
        #endif
        return Date().timeIntervalSince(session.vitals?.at ?? .distantPast) > 30
    }
    private var startedAt: Date? { session.events.last { $0.kind == .started }?.at }
    private var pulseRetryAt = Date.distantPast
    private var pulseRetries = 0
    func retryPulse() { pulseRetryAt = Date(); Diag.log("pulse retry"); health.retry() }
    /// Само, раз в минуту и не больше пяти раз подряд; дальше — кнопка.
    private func retryPulseIfLost() {
        guard pulseLost else { pulseRetries = 0; return }
        guard pulseRetries < 5, Date().timeIntervalSince(pulseRetryAt) > 60 else { return }
        pulseRetries += 1; retryPulse()
    }
    var watchRunningWorkout: Bool { Date().timeIntervalSince(lastRemoteVitals) < 60 }

    /// Пульс по ходу тренировки — для графика на итоге; замер раз в 5 секунд, переживает перезапуск.
    private(set) var pulse: [PulsePoint] = []
    private var pulseWorkout: UUID?
    private func recordPulse() {
        if pulseWorkout != session.currentWorkout {
            pulseWorkout = session.currentWorkout
            pulse = pulseWorkout.flatMap { UserDefaults.standard.data(forKey: "pulse.\($0)") }.flatMap { try? JSONDecoder().decode([PulsePoint].self, from: $0) } ?? []
        }
        let t = Int(state.activeElapsed)
        guard let w = pulseWorkout, state.status == .running, heartRate > 0, t >= (pulse.last?.t ?? -5) + 5 else { return }
        pulse.append(PulsePoint(t: t, hr: heartRate))
        UserDefaults.standard.set(try? JSONEncoder().encode(pulse), forKey: "pulse.\(w)")
    }

    private var kcalAcc: Double = 0
    private var kcalTick = Date.distantPast
    private var kcalWorkout: UUID?
    /// Расход за повторы без пульса: пересчитывается по записям, поэтому правки его меняют.
    private var repEnergy = RepEnergy()
    private var repKcal: Double = 0

    /// Одна секунда расхода: по пульсу, если он есть, иначе по MET текущего шага.
    private func accumulateKcal() {
        let now = Date()
        if kcalWorkout != session.currentWorkout {
            kcalWorkout = session.currentWorkout; kcalTick = now
            kcalAcc = kcalWorkout.map { UserDefaults.standard.double(forKey: "kcal.\($0)") } ?? 0   // перезапуск приложения не обнуляет расход
            repEnergy = kcalWorkout.flatMap { UserDefaults.standard.data(forKey: "repkcal.\($0)") }.flatMap { try? JSONDecoder().decode(RepEnergy.self, from: $0) } ?? RepEnergy()
        }
        // Без пульса повторы оцениваются по самим повторам, а не по времени на упражнении.
        let pulseNow = session.vitals?.energyPulse(at: now) ?? 0
        let before = repEnergy
        repKcal = repEnergy.update(state.results, byPulse: pulseNow > 30) { r in
            state.plan.first { $0.id == r.id }.map { body.kcalForReps(step: $0, reps: 1, extraKg: weightKg) } ?? 0
        }
        if repEnergy != before, let w = kcalWorkout { UserDefaults.standard.set(try? JSONEncoder().encode(repEnergy), forKey: "repkcal.\(w)") }
        // Заставка перед стартом в расход не идёт.
        guard state.status == .running, state.phase != .intro else { kcalTick = now; return }
        // До 5 минут за раз: в кармане приложение засыпает, а человек работает — после пробуждения расход догоняет.
        let dt = max(0, min(300, now.timeIntervalSince(kcalTick)))
        kcalTick = now
        guard dt > 0 else { return }
        let s = plan.indices.contains(state.stepIndex) ? plan[state.stepIndex] : nil
        kcalAcc += body.kcalPerSecond(heartRate: session.vitals?.energyPulse(at: now) ?? 0, step: s, resting: state.phase == .rest, extraKg: weightKg) * dt
        if let w = kcalWorkout { UserDefaults.standard.set(kcalAcc, forKey: "kcal.\(w)") }
    }

    /// Данные тела: телефон берёт из профиля, часы получают с телефона.
    private var body: BodyProfile { Self.bodyProfile }
    static var bodyProfile: BodyProfile {
        UserDefaults.standard.data(forKey: "body").flatMap { try? JSONDecoder().decode(BodyProfile.self, from: $0) } ?? BodyProfile()
    }

    #if os(iOS)
    /// Весь ход идущей тренировки часам: одиночное событие «старт» теряется, пока приложение часов открывается.
    func catchUpWatch() {
        let st = session.state().status
        guard st == .running || st == .paused else { return }
        link.send(.journal(session.events))
        link.send(.snapshot(session.snapshot))
    }
    #endif

    #if os(iOS)
    /// Здесь ничего не идёт, а на сервере лежит незаконченная тренировка (переустановили, сменили телефон) —
    /// предложить продолжить. Время с последнего сохранения считается паузой.
    func restoreFromServer() async {
        guard !state0Active, let f = await LiveSync.find(), !state0Active else { return }
        if journal.events.contains(where: { $0.workout == f.workout && ($0.kind == .finished || $0.kind == .discarded) }) {
            LiveSync.forget(f.workout); return
        }
        guard install(planData: f.plan, broadcast: false) else { return }
        minimized = true; staleOnLaunch = true
        planTitle = f.title
        try? session.receive(.journal(f.events))
        if session.state().status == .running {
            let saved = max(f.at, f.events.map(\.at).max() ?? f.at)
            session.now = { saved }
            try? session.perform(.paused)
            session.now = { Date() }
        }
        refresh()
    }
    #endif

    /// Последний замер идущей тренировки лежит и на диске: перезапуск приложения и новый план его не стирают.
    private func keepVitals() {
        guard let v = session.vitals, let d = try? JSONEncoder().encode(v) else { return }
        UserDefaults.standard.set(d, forKey: "vitals.last")
    }
    private func restoreVitals() {
        guard session.vitals == nil, let d = UserDefaults.standard.data(forKey: "vitals.last"), let v = try? JSONDecoder().decode(Vitals.self, from: d) else { return }
        session.setVitals(v)   // чужую тренировку отвергнет сам сеанс
    }

    /// Часы открываются в момент нажатия «Начать», не дожидаясь загрузки плана.
    func wakeWatch() { health.wake() }

    private func gotVitals(_ hr: Int, _ avg: Int, _ mx: Int, _ mn: Int, _ kcal: Int, _ at: Date) {
        guard let w = session.currentWorkout else { return }
        #if os(iOS)
        if Date().timeIntervalSince(lastRemoteVitals) < 15 { return }
        #endif
        let v = Vitals(workout: w, heartRate: hr, hrAvg: avg, hrMax: mx, hrMin: mn, kcal: kcal, at: at)
        session.setVitals(v)
        keepVitals()
        logPulse("own", v)
        #if os(watchOS)
        let out = Message.vitals(session.vitals ?? v)
        if Date().timeIntervalSince(lastVitalsSend) >= 1 { lastVitalsSend = Date(); link.send(out) }
        #endif
        refresh()
    }

    private func receive(_ m: Message) {
        if case .vitals = m {} else { Diag.log("received \(String(describing: m).prefix(40))") }
        if case .plan(let d) = m {
            planNote = takePlan(d) ? tf("план: получен %@ Б", d.count) : tf("план: получен %@ Б, не разобран", d.count)
            return
        }
        if case .vitals(let v) = m { lastRemoteVitals = Date(); logPulse("remote", v) }
        let before = session.currentWorkout
        try? session.receive(m)
        if case .vitals = m { keepVitals() }
        placeHeldPlan(after: before)
        #if os(iOS)
        // Часы говорят о другой тренировке — значит, начало нашей до них не дошло.
        if case .snapshot(let s) = m, s.workout != session.currentWorkout { catchUpWatch() }
        #endif
        refresh()
    }

    /// План соседа, отложенный до его «старта»: пока своя тренировка не закрыта, чужой план её не трогает.
    private var heldPlan: Data?
    private func takePlan(_ d: Data) -> Bool {
        guard let input = try? JSONDecoder().decode(PlanInput.self, from: d) else { return false }
        let mine = session.currentWorkout.map { $0.uuidString == UserDefaults.standard.string(forKey: "startedHere") } ?? false
        guard session.acceptsNow(buildPlan(input), startedHere: mine) else { heldPlan = d; return true }
        return install(planData: d, broadcast: false)
    }
    /// Сосед начал новую тренировку — теперь отложенный план её.
    private func placeHeldPlan(after before: UUID?) {
        guard let d = heldPlan, session.currentWorkout != before, let input = try? JSONDecoder().decode(PlanInput.self, from: d),
              session.fits(buildPlan(input)) else { return }
        heldPlan = nil
        install(planData: d, broadcast: false)
    }

    /// Поставить план тренировки (с сервера через телефон или присланный телефоном).
    @discardableResult
    func install(planData: Data, broadcast: Bool) -> Bool {
        #if os(iOS)
        let planData = withSideRest(planData, UserDefaults.standard.integer(forKey: "sideRestSec"))
        #endif
        guard let input = try? JSONDecoder().decode(PlanInput.self, from: planData) else { return false }
        if planData == self.planData { return true }   // тот же план повторно — ничего не менять
        self.planData = planData
        try? planData.write(to: docs.appendingPathComponent("plan.json"), options: .atomic)
        planInput = input
        phaseNames = Model.phaseNames(planData)
        vocalVoice = Model.vocalVoice(planData)
        session = Session(plan: buildPlan(input), options: Model.options(for: input), journal: journal)
        wire()
        restoreVitals()   // план поменялся — пульс той же тренировки остаётся на экране
        if broadcast {
            link.send(.plan(planData))
            #if os(iOS)
            Task { _ = try? await API.shared.me(); Link.pushLang() }   // свежие вес и возраст — и на часы
            Link.pushLang()   // и контекстом: доедет, даже если часы в этот момент закрыты
            #endif
        }
        refresh()
        return true
    }

    /// Пока плана с сервера нет — настоящая сборка `buildPlan` из тестового набора (разминка со Skin the Cat, основная, стороны).
    static func samplePlan() -> [PlanStep] {
        func ex(_ id: String, _ ru: String, _ en: String, type: String, reps: Int? = nil, dur: Int? = nil, side: Bool = false) -> PlanItem {
            PlanItem(id: id, reps: reps, durationSec: dur, restSec: 60, sets: 3,
                     exercise: ExerciseSpec(id: id, nameRu: ru, nameEn: en, exerciseType: type, defaultReps: reps,
                                            defaultDurationSec: dur, perSide: side, sideMode: side ? "EACH" : nil))
        }
        var warm = ex("w1", "Skin the Cat", "Skin the Cat", type: "REPS", reps: 1); warm.sets = 1
        return buildPlan(PlanInput(
            main: [ex("m1", tr("Подтягивания"), "Pull-ups", type: "REPS", reps: 8),
                   ex("m2", tr("Отжимания"), "Push-ups", type: "REPS", reps: 15),
                   ex("m3", tr("Планка сбоку"), "Side plank", type: "TIME", dur: 30, side: true)],
            cycles: 1, cycleRestSec: 60, restBetweenExerciseSec: 60, warmupItems: [warm]))
    }

    var stepTitle: String { state.stepIndex < plan.count ? plan[state.stepIndex].name : "—" }

    /// План с правками — из уже посчитанного состояния: `session.plan` каждый раз проигрывает журнал заново.
    var plan: [PlanStep] { state.plan.isEmpty ? session.plan : state.plan }
    private func weightKey(_ i: Int) -> String { plan.indices.contains(i) ? plan[i].weightKey : "" }
    /// Вес текущего упражнения; вернулись «назад» — вес той записи.
    var weightKg: Double {
        guard let r = state.revisit else { return weight(at: state.stepIndex) }
        return r.weightKg ?? state.revisitIndex.flatMap { resultWeights.indices.contains($0) ? resultWeights[$0] : nil } ?? weight(at: state.stepIndex)
    }
    /// Приоритет: выставленный в этой тренировке (на любом устройстве) → вес из плана → прошлый по упражнению → 10 кг для снаряда.
    func weight(at i: Int) -> Double {
        let k = weightKey(i)
        if let v = state.weights[k] { return v }
        if plan.indices.contains(i), plan[i].planWeightKg > 0 { return plan[i].planWeightKg }
        if let v = exerciseWeights[k] { return v }
        return plan.indices.contains(i) && plan[i].weighted ? 10 : 0
    }
    /// Вес идёт в журнал: второе устройство показывает его же, и в запись уходит одно число, кто бы её ни отправил.
    func bumpWeight(_ d: Double) {
        let k = weightKey(state.stepIndex); guard !k.isEmpty else { return }
        let v = min(500, (max(0, weightKg + d) * 2).rounded() / 2)          // шаг 0,5 кг
        guard v != weightKg else { return }
        act(.planEdited(.setWeight(exerciseId: k, kg: v)))
    }
    /// Веса, с которыми начинаем или отмечаем подход, — в журнал: на часах и телефоне запомнены разные.
    private func pinWeights(_ steps: Range<Int>) {
        let now = session.state()
        var seen = Set(now.weights.keys)
        for i in steps where now.plan.indices.contains(i) {
            let s = now.plan[i]
            guard s.phase == .main, s.weighted, seen.insert(s.weightKey).inserted else { continue }
            try? session.perform(.planEdited(.setWeight(exerciseId: s.weightKey, kg: weight(at: i))))
        }
    }

    func bumpReps(_ d: Int) { setReps(reps + d) }
    /// Повторы для «пропустить»: подставленное число — ещё не сделанное, засчитываем только вписанное человеком.
    var skipReps: Int { (step?.bySets == true || step?.targetReps != nil || step?.openReps == true) && state.revisit == nil && reps == lastPlanned ? 0 : reps }

    /// «Сумма»: перейти к другому упражнению. Уже вписанный подход сначала засчитывается, чтобы он не пропал.
    func switchSum(_ id: String) {
        guard id != step?.id || state.phase == .rest else { return }
        if state.phase == .exercise, state.revisit == nil, reps > 0, reps != lastPlanned { act(.stepCompleted(reps: reps)) }
        act(.planEdited(.goTo(stepId: id)))
    }

    // MARK: правка плана на экране «НАЧАЛО» (и на телефоне, и на часах)
    private var step: PlanStep? { plan.indices.contains(state.stepIndex) ? plan[state.stepIndex] : nil }
    var plannedReps: Int { step?.reps ?? 0 }
    var plannedDuration: Int { step?.duration ?? 0 }
    var plannedSets: Int { step?.totalSets ?? 1 }
    /// Повторы упражнения, которое ещё не началось.
    func bumpPlannedReps(_ d: Int) { guard let s = step else { return }; act(.plannedRepsSet(step: state.stepIndex, reps: max(0, s.reps + d))) }
    /// Время упражнения «на время».
    func bumpPlannedDuration(_ d: Int) { guard let s = step else { return }; act(.planEdited(.setDuration(exerciseId: s.exerciseId, phase: s.phase, seconds: max(5, s.duration + d)))) }
    /// Сколько подходов осталось сделать.
    func bumpPlannedSets(_ d: Int) { guard let s = step else { return }; act(.planEdited(.setSets(exerciseId: s.exerciseId, phase: s.phase, total: max(1, s.totalSets + d)))) }
    /// Повторы идущего упражнения: на экране сразу, в журнал (и на второе устройство) — когда человек перестал крутить.
    func setReps(_ v: Int) {
        guard v != reps else { return }
        if let r = rightReps { rightReps = max(1, r + max(0, v) - reps) }   // «−/+» меняют обе стороны
        reps = max(0, v)
        // Порция общего числа — не правка плана: в журнал идёт только отметкой «сделал».
        guard state.phase == .exercise, step?.targetReps == nil || step?.isLadder == true else { return }
        editReps(step: state.stepIndex, reps)
    }
    /// Стороны порознь: правая больше не идёт за левой.
    func setSides(left: Int, right: Int) {
        let l = max(1, left), r = max(1, right)
        rightReps = nil
        setReps(l)
        rightReps = r == l ? nil : r
    }
    /// Повторы упражнения впереди (экран отдыха и заставки) и идущего.
    func editReps(step i: Int, _ v: Int) {
        pendingReps = (i, max(1, v))
        repsTask?.cancel()
        repsTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            if !Task.isCancelled { self?.flushReps() }
        }
        objectWillChange.send()
    }
    private(set) var pendingReps: (step: Int, reps: Int)?
    private var repsTask: Task<Void, Never>?
    private var lastPlanned = -1
    private func flushReps() {
        repsTask?.cancel()
        guard let p = pendingReps else { return }
        pendingReps = nil
        act(.plannedRepsSet(step: p.step, reps: p.reps))
    }

    func refresh() {
        try? session.tick()   // план пройден — тренировка завершается сама
        state = session.state()
        if minimized, state.status == .idle || state.status == .closed || state.status == .discarded { minimized = false; staleOnLaunch = false }
        // Калории считаем сами по формуле старого приложения (Keytel по пульсу, иначе MET Айнсворта),
        // а не берём сумму HealthKit: та включает всё, что часы накопили до старта.
        heartRate = session.vitals?.shownPulse ?? 0
        loadEarlierPulse()
        retryPulseIfLost()
        #if os(iOS)
        watchStatus = link.watch.map { WatchStatus(appInstalled: $0.installed, reachable: $0.reachable, session: health.watchSession, lastSample: session.vitals?.at, now: Date()) }
        #endif
        if !state.learnedPace.isEmpty, state.learnedPace != lastLearned { lastLearned = state.learnedPace; PaceStore.record(state.learnedPace) }
        if state.status != .paused, idlePaused { idlePaused = false }
        autoPauseIfIdle()
        PauseNudge.update(paused: state.status == .paused && WorkoutPrefs.bool(WorkoutPrefs.nudge))
        recordPulse()
        accumulateKcal()
        kcal = Int((kcalAcc + repKcal).rounded())
        #if os(iOS)
        // Запасной канал пульса на телефоне: последний сэмпл из «Здоровья» раз в 5 секунд.
        if state.status == .running || state.status == .paused { (health as? PlatformHealth)?.pollHR() }
        #endif
        // Вход в новую фазу: повторы — по плану, длина отдыха — первый наблюдаемый остаток.
        let key = "\(session.currentWorkout?.uuidString ?? "")-\(state.stepIndex)-\(state.phase)-\(state.revisitIndex ?? -1)"
        if state.stepIndex < state.plan.count {
            let st = state.plan[state.stepIndex]
            // «На максимум»: сначала ноль, дальше число прошлого подхода; человек вписывает своё.
            let fromZero = st.openReps
            let volume = st.targetReps != nil && !st.isLadder && st.type == .reps   // общее число: сначала ноль, потом число прошлого подхода
            // Вернулись «назад» — на экране засчитанное число и тот вес, что был записан.
            let planned = state.revisit.map(\.reps) ?? (volume ? sumPrefill(state) : fromZero ? maxPrefill(state) : state.repsOverrides[state.stepIndex] ?? st.reps)
            // Новое число из журнала (в том числе с другого устройства) сразу на экране.
            if key != phaseKey {
                // Прошлый круг сделан по-разному на стороны — в этом та же разница.
                let last = state.revisit ?? state.results.last { $0.id == st.id && !$0.skipped }
                rightReps = st.sides == 2 && !volume ? last.flatMap { l in l.right.map { max(1, planned + $0 - l.reps) } } : nil
                if rightReps == planned { rightReps = nil }
            } else if planned != lastPlanned, planned != reps, let r = rightReps { rightReps = max(1, r + planned - reps) }
            if key != phaseKey || planned != lastPlanned { reps = planned; lastPlanned = planned }
        }
        if key != phaseKey {
            phaseKey = key
            restTotal = Int((state.phaseRemaining ?? 0).rounded(.up))
        }
        // Каждому новому результату — вес, который стоял в момент записи.
        if weightsWorkout != session.currentWorkout {
            weightsWorkout = session.currentWorkout   // веса переживают перезапуск: после вылета результат уходит с ними
            resultWeights = weightsWorkout.flatMap { UserDefaults.standard.array(forKey: "weights.\($0)") as? [Double] } ?? []
        }
        let weightsBefore = resultWeights
        if resultWeights.count > state.results.count { resultWeights.removeLast(resultWeights.count - state.results.count) }
        while resultWeights.count < state.results.count {
            let r = state.results[resultWeights.count]
            let i = plan.firstIndex(where: { $0.id == r.id }) ?? state.stepIndex
            resultWeights.append(r.weightKg ?? weight(at: i))
        }
        for (i, r) in state.results.enumerated() { if let v = r.weightKg { resultWeights[i] = v } }
        // Запоминаем на следующий раз на обоих устройствах, где бы вес ни выставили.
        if !state.weights.allSatisfy({ exerciseWeights[$0.key] == $0.value }) {
            exerciseWeights.merge(state.weights) { $1 }
            UserDefaults.standard.set(exerciseWeights, forKey: "exerciseWeights")
        }
        if resultWeights != weightsBefore, let w = weightsWorkout { UserDefaults.standard.set(resultWeights, forKey: "weights.\(w)") }
        #if os(iOS)
        Cues.shared.update(state: state, plan: plan, workout: session.currentWorkout)
        let vocalStep = state.stepIndex < plan.count ? plan[state.stepIndex].voiceId : ""
        VocalPiano.shared.update(exercise: vocalStep, voice: vocalVoice, active: state.status == .running && state.phase == .exercise,
                                 stepKey: "\(session.currentWorkout?.uuidString ?? "")-\(state.stepIndex)")
        StepNotes.update(state: state, plan: plan, workout: session.currentWorkout)
        Quiet.update(state: state, workout: session.currentWorkout)
        LiveSync.update(state: state, workout: session.currentWorkout, events: session.events, plan: planData, title: planTitle, waiting: minimized && staleOnLaunch)
        #endif
        #if os(watchOS)
        WatchCues.shared.update(state: state, plan: plan, workout: session.currentWorkout)
        #endif
        // Часы — основное устройство: сеанс Health стартует у них при любом running/paused (в т.ч. по команде с телефона).
        #if os(watchOS)
        StepsModel.shared.workout(active: state.status == .running || state.status == .paused)
        if awaitingPhone, state.status == .running || state.status == .paused { awaitingPhone = false }
        if state.needsHealthSession { health.setPaused(state.status == .paused) }
        if state.needsHealthSession && !health.alive && (health.closedWorkout != session.currentWorkout || state.reopened > healthReopened) { healthReopened = state.reopened; health.alive = true; health.start() }
        #endif
        #if os(iOS)
        // Экран не гаснет, пока открыт плеер (в старом приложении так и было).
        let playing = !minimized && state.status != .idle && state.status != .closed && state.status != .discarded
        if UIApplication.shared.isIdleTimerDisabled != playing { UIApplication.shared.isIdleTimerDisabled = playing }
        #endif
        Reminders.update(state: state, workout: session.currentWorkout)
        healthText = (health.alive ? tr("жив") : health.lastEnd) + " · HK: " + health.real
        submitIfFinished()
    }

    /// Часы: iPhone попросил начать тренировку — поднять сеанс HealthKit, если он ещё не жив (не дожидаясь экрана).
    func startHealthIfNeeded() {
        guard !health.alive else { return }
        if state.status != .running && state.status != .paused { health.grace = PhoneStartGrace(since: Date(), before: session.currentWorkout) }
        health.alive = true; health.lastEnd = "—"; health.start()
    }

    private var healthReopened = 0
    #if os(iOS)
    static weak var live: Model?
    /// Можно ли продолжить эту сделанную тренировку: последняя на этом телефоне, закончена раньше срока, сегодня.
    func canContinue(_ w: UUID) -> Bool {
        let s = session.state()
        guard session.currentWorkout == w, session.planFits, s.status == .finished || s.status == .closed, !s.finishedByPlan,
              !submitting.contains(w), !UserDefaults.standard.bool(forKey: "edited.\(w)"),
              let end = session.events.last(where: { $0.kind == .finished })?.at else { return false }
        return Calendar.current.isDateInToday(end)
    }
    func continueFinished(_ w: UUID) {
        guard canContinue(w) else { return }
        minimized = false; staleOnLaunch = false; idlePaused = false
        act(.reopened)
        health.alive = true; health.lastEnd = "—"; health.start()
        act(.resumed)
        catchUpWatch()
    }
    #endif

    func act(_ k: EventKind) {
        if case .plannedRepsSet = k {} else { flushReps() }   // несохранённая правка уходит раньше действия
        if case .stepCompleted = k, state.revisit == nil { pinWeights(state.stepIndex..<state.stepIndex + 1) }
        // Стороны сделаны по-разному: сразу после отметки уточняем её запись.
        var sides: EventKind?
        if case .stepCompleted(let l) = k, l > 0, let r = rightReps, r != l, state.phase == .exercise, step?.sides == 2 {
            sides = .sideRepsSet(index: state.revisitIndex ?? state.results.count, left: l, right: r)
        }
        try? session.perform(k)
        if let sides { try? session.perform(sides) }
        if k == .started {
            for e in WorkoutPrefs.startEdits { try? session.perform(.planEdited(e)) }
            state = session.state(); pinWeights(plan.indices)
        }
        #if os(iOS)
        Link.pushLang()   // контекстом приложения: доедет и до закрытых часов
        #endif
        // Веса идут в ногу с результатами: удаление снимает свой вес («назад» запись не стирает).
        switch k {
        case .resultRemoved(let i): if resultWeights.indices.contains(i) { resultWeights.remove(at: i) }
        default: break
        }
        if k == .started { health.alive = true; health.lastEnd = "—"; health.start() }
        refresh()
    }

    /// Результат на сервер: сначала в очередь на диске (`Outbox`), потом отправка; всё, что не ушло, повторяется само
    /// (при запуске, раз в ~20 с и по кнопке «Повторить сейчас»), в том числе после закрытия приложения.
    private var submitting = Set<UUID>()
    private var lastSubmitTry = Date.distantPast
    func retrySubmit() { lastSubmitTry = .distantPast; submitIfFinished() }
    /// Неотправленную удалили: сама она больше не появится.
    func dropUnsent(_ w: UUID) {
        UserDefaults.standard.set(true, forKey: "dropped.\(w)")
        Outbox.remove(w); unsent = Outbox.unsentCount
    }
    /// Отправить одну сейчас; nil — дошла, иначе почему нет.
    func sendUnsent(_ w: UUID) async -> String? {
        guard !submitting.contains(w) else { return tr("Уже отправляется") }
        Outbox.requeue(w); submitting.insert(w)
        defer { submitting.remove(w); unsent = Outbox.unsentCount }
        let revision = Outbox.revision(w)
        switch await Outbox.send(w) {
        case .sent:
            UserDefaults.standard.set(true, forKey: "submitted.\(w)")
            UserDefaults.standard.set(true, forKey: Self.sentKey(w, revision))
            #if os(iOS)
            Publisher.shared.submitted(w)
            #endif
            return nil
        case .retryLater(let why): return why
        case .rejected(let code): return tf("Сервер отказал: %@", code)
        }
    }
    private var lastLearned: [String: LearnedPace] = [:]
    private var idleHandled = ""
    /// 3 минуты без нажатия: сигнал и пауза сами, один раз на подход. Выключается в настройках (`AutoPause`).
    private func autoPauseIfIdle() {
        guard state.status == .running, state.idleSuspected else { return }
        guard WorkoutPrefs.bool(WorkoutPrefs.autoPause) else { return }
        #if os(iOS)
        if watchRunningWorkout { return }   // тренировку ведут часы: паузу ставят они, телефон её повторяет
        #endif
        let key = "\(session.currentWorkout?.uuidString ?? "")-\(state.stepIndex)-\(state.plan.count)-\(state.results.count)-\(state.phase)"
        guard idleHandled != key else { return }
        idleHandled = key
        #if os(iOS)
        Cues.shared.play("end")
        #else
        WKInterfaceDevice.current().play(.notification)
        #endif
        idlePaused = true
        act(.paused)
    }
    private func submitIfFinished() {
        PaceStore.sync()
        #if os(iOS)
        Publisher.shared.holding = state.status == .finished ? session.currentWorkout : nil
        #endif
        // Только по своему плану: чужой записал бы не ту тренировку.
        if let w = session.currentWorkout, session.planFits, state.status == .finished || state.status == .closed,
           !UserDefaults.standard.bool(forKey: Self.sentKey(w, state.reopened)), !UserDefaults.standard.bool(forKey: "dropped.\(w)"), !submitting.contains(w),
           !Outbox.isPending(w) || Outbox.revision(w) < state.reopened,
           let body = SubmitBody.make(session: session, state: state, workoutId: planInput?.workoutId, weights: resultWeights, phaseNames: phaseNames, kcal: kcal, title: planTitle, format: planInput?.formatCode ?? "") {
            if !Outbox.put(w, body, replace: state.reopened > 0) { submitNote = tr("Не удалось сохранить на телефоне") }
            unsent = Outbox.unsentCount
        }
        #if os(iOS)
        Publisher.shared.flush()
        #endif
        guard Date().timeIntervalSince(lastSubmitTry) > 20 else { return }
        #if os(watchOS)
        // Часы отправляют сами (занимаются и без телефона), но телефону, пока он рядом, даём минуту: у него веса и фото.
        if WCSession.default.isReachable, state.status == .finished || state.status == .closed,
           let end = session.events.last(where: { $0.kind == .finished })?.at, Date().timeIntervalSince(end) < 60 { return }
        #endif
        let queued = Outbox.pending
        if unsent != Outbox.unsentCount { unsent = Outbox.unsentCount }
        let todo = queued.filter { !submitting.contains($0) }
        guard !todo.isEmpty else { return }
        lastSubmitTry = Date()
        let current = session.currentWorkout
        for w in todo {
            submitting.insert(w)
            Task { @MainActor in
                defer { submitting.remove(w); unsent = Outbox.unsentCount }
                submitFailed.remove(w)
                let revision = Outbox.revision(w)
                switch await Outbox.send(w) {
                case .sent:
                    UserDefaults.standard.set(true, forKey: "submitted.\(w)")
                    UserDefaults.standard.set(true, forKey: Self.sentKey(w, revision))
        #if os(iOS)
                    Publisher.shared.submitted(w)
        #endif
                    if w == current { submitNote = tr("Сохранено на сервере") }
                case .retryLater(let why):
                    submitFailed.insert(w)
                    if w == current { submitNote = tf("На сервер не ушло: %@", why) }
                case .rejected(let code): if w == current { submitNote = tf("На сервер не ушло: %@", "\(code)") }
                }
            }
        }
    }
}
