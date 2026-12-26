import HealthKit
import WatchConnectivity
import TurnikEngine

/// Зеркальный сеанс на iPhone: его создают часы; здесь только держим ссылку и закрываем по правилу И-1.
final class PlatformHealth: HealthFlag, HKWorkoutSessionDelegate, @unchecked Sendable {
    private let store = HKHealthStore()
    private var mirrored: HKWorkoutSession?
    private var queries: [HKAnchoredObjectQuery] = []
    private let lock = NSLock()
    private var hrValues: [Double] = []
    private var seen = Set<UUID>()
    private var latest: (at: Date, bpm: Double)?
    private var began = Date.distantFuture

    override init() {
        super.init()
        // Регистрировать при каждом запуске (WWDC23 10023): зеркало может прийти в любой момент.
        store.workoutSessionMirroringStartHandler = { [weak self] s in
            Diag.log("mirrored session received")
            s.delegate = self
            self?.mirrored = s
            self?.alive = true; self?.real = tr("зеркало получено")
            self?.onLinked?()
        }
    }

    private var config: HKWorkoutConfiguration {
        let c = HKWorkoutConfiguration(); c.activityType = .traditionalStrengthTraining; c.locationType = .indoor; return c
    }

    /// Старт с телефона: доступ к пульсу, запуск часового приложения (оно начнёт сеанс) и чтение пульса из «Здоровья»
    /// как запасной канал — часы пишут пульс в «Здоровье» во время тренировки.
    override func start() {
        #if DEBUG
        // Прогоны в симуляторе: системное окно доступа всплывает на каждой тренировке и закрывает экран целиком.
        if ProcessInfo.processInfo.environment["TURNIK_NO_HEALTH"] != nil { real = "off (TURNIK_NO_HEALTH)"; return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { real = tr("HealthKit недоступен"); return }
        let hr = HKQuantityType(.heartRate), kc = HKQuantityType(.activeEnergyBurned)
        let began = Date()
        wake()
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [hr, kc]) { [weak self] ok, err in
            Diag.log("phone health auth ok=\(ok) error=\(err?.localizedDescription ?? "-")")
            guard let self else { return }
            if !ok { self.real = tf("доступ отклонён: %@", err?.localizedDescription ?? "-") }
            self.watch(since: began)
        }
    }

    /// Для запуска разрешение «Здоровья» не нужно (так было и в старом приложении): окно разрешения не должно задерживать часы.
    override func wake() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let w = WCSession.default
        Diag.log("wake: paired=\(w.isPaired) installed=\(w.isWatchAppInstalled) reachable=\(w.isReachable)")
        store.startWatchApp(with: config) { [weak self] started, e in
            Diag.log("startWatchApp started=\(started) error=\(e.map { String(describing: $0) } ?? "-")")
            if !started { self?.real += tf(" часы: %@", e?.localizedDescription ?? tr("не запущены")) }
        }
    }

    /// Разбудить часы ещё раз (они поднимут сеанс и зеркало) и заново подписаться на пульс из «Здоровья».
    override func retry() {
        guard alive else { return }
        wake()
        watch(since: began == .distantFuture ? Date() : began)
    }

    private func watch(since began: Date) {
        stopQueries()
        lock.lock(); hrValues = []; seen = []; latest = nil; self.began = began; lock.unlock()
        let pred = HKQuery.predicateForSamples(withStart: began, end: nil)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        func make(_ type: HKQuantityType, _ add: @escaping @Sendable ([HKQuantitySample]) -> Void) {
            let q = HKAnchoredObjectQuery(type: type, predicate: pred, anchor: nil, limit: HKObjectQueryNoLimit) { _, new, _, _, _ in
                add((new as? [HKQuantitySample]) ?? [])
            }
            q.updateHandler = { _, new, _, _, _ in add((new as? [HKQuantitySample]) ?? []) }
            store.execute(q); queries.append(q)
        }
        make(HKQuantityType(.heartRate)) { [weak self] s in self?.took(s) }
    }

    /// Каждый замер учитывается один раз; наружу отдаётся самый поздний и только пока он свежий.
    private func took(_ samples: [HKQuantitySample]) {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        lock.lock()
        let new = samples.filter { seen.insert($0.uuid).inserted }
        hrValues.append(contentsOf: new.map { $0.quantity.doubleValue(for: bpm) })
        for s in new where s.endDate > (latest?.at ?? .distantPast) { latest = (s.endDate, s.quantity.doubleValue(for: bpm)) }
        let h = hrValues, last = latest
        lock.unlock()
        guard !new.isEmpty, let last else { return }
        onVitals?(Int(last.bpm.rounded()), Int((h.reduce(0, +) / Double(h.count)).rounded()), Int((h.max() ?? 0).rounded()), Int((h.min() ?? 0).rounded()), 0, last.at)
    }

    private func stopQueries() { queries.forEach { store.stop($0) }; queries = [] }

    /// Пульс «вытягиванием»: раз в 5 секунд берём последний сэмпл из «Здоровья».
    /// Push-запрос с начала тренировки в фоне молчит, а часы пишут пульс в «Здоровье» постоянно —
    /// без этого на телефоне пульс оставался нулём.
    private var lastPoll = Date.distantPast
    func pollHR() {
        guard alive, Date().timeIntervalSince(lastPoll) >= 5 else { return }
        lastPoll = Date()
        let from = max(began, Date().addingTimeInterval(-60))
        guard from < Date() else { return }
        let pred = HKQuery.predicateForSamples(withStart: from, end: nil)
        let q = HKSampleQuery(sampleType: HKQuantityType(.heartRate), predicate: pred, limit: 20,
                              sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { [weak self] _, samples, _ in
            self?.took((samples as? [HKQuantitySample]) ?? [])
        }
        store.execute(q)
    }

    override var watchSession: Bool? { mirrored != nil ? true : lastEnd == "—" ? nil : false }

    override var isAlive: Bool { alive && (mirrored != nil || true) }

    override func sendRemote(_ data: Data) { mirrored?.sendToRemoteWorkoutSession(data: data) { _, _ in } }

    override func end(save: Bool) {
        alive = false; closedWorkout = current()
        lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи")
        // Основной сеанс закрывают и записывают часы, получив «финиш» или «выход»; телефон только отпускает зеркало.
        mirrored = nil
        stopQueries()
    }
    func workoutSession(_ ws: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        real = tf("зеркало: %@", to.rawValue)
        if to == .ended { alive = false; mirrored = nil }
    }
    func workoutSession(_ ws: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        data.forEach { onRemote?($0) }   // после сна приходит пачка: события нужны все, показатели перекроет последний
    }
    func workoutSession(_ ws: HKWorkoutSession, didFailWithError error: Error) {}
}
