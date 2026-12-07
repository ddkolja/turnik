import HealthKit
import TurnikEngine

/// Зеркальный сеанс на iPhone: его создают часы; здесь только держим ссылку и закрываем по правилу И-1.
final class PlatformHealth: HealthFlag, HKWorkoutSessionDelegate, @unchecked Sendable {
    private let store = HKHealthStore()
    private var mirrored: HKWorkoutSession?
    private var queries: [HKAnchoredObjectQuery] = []
    private let lock = NSLock()
    private var hrValues: [Double] = []
    private var kcalTotal = 0.0

    override init() {
        super.init()
        // Регистрировать при каждом запуске (WWDC23 10023): зеркало может прийти в любой момент.
        store.workoutSessionMirroringStartHandler = { [weak self] s in
            s.delegate = self
            self?.mirrored = s
            self?.alive = true; self?.real = tr("зеркало получено")
        }
    }

    private var config: HKWorkoutConfiguration {
        let c = HKWorkoutConfiguration(); c.activityType = .traditionalStrengthTraining; c.locationType = .indoor; return c
    }

    /// Старт с телефона: доступ к пульсу, запуск часового приложения (оно начнёт сеанс) и чтение пульса из «Здоровья»
    /// как запасной канал — часы пишут пульс в «Здоровье» во время тренировки.
    override func start() {
        guard HKHealthStore.isHealthDataAvailable() else { real = tr("HealthKit недоступен"); return }
        let hr = HKQuantityType(.heartRate), kc = HKQuantityType(.activeEnergyBurned)
        let began = Date()
        store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [hr, kc]) { [weak self] ok, err in
            guard let self else { return }
            if !ok { self.real = tf("доступ отклонён: %@", err?.localizedDescription ?? "-") }
            self.store.startWatchApp(with: self.config) { started, e in
                if !started { self.real += tf(" часы: %@", e?.localizedDescription ?? tr("не запущены")) }
            }
            self.watch(since: began)
        }
    }

    private func watch(since began: Date) {
        stopQueries()
        lock.lock(); hrValues = []; kcalTotal = 0; lock.unlock()
        let pred = HKQuery.predicateForSamples(withStart: began, end: nil)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        func make(_ type: HKQuantityType, _ unit: HKUnit, _ add: @escaping @Sendable ([Double]) -> Void) {
            let q = HKAnchoredObjectQuery(type: type, predicate: pred, anchor: nil, limit: HKObjectQueryNoLimit) { [weak self] _, new, _, _, _ in
                self?.took((new as? [HKQuantitySample])?.map { $0.quantity.doubleValue(for: unit) } ?? [], add)
            }
            q.updateHandler = { [weak self] _, new, _, _, _ in
                self?.took((new as? [HKQuantitySample])?.map { $0.quantity.doubleValue(for: unit) } ?? [], add)
            }
            store.execute(q); queries.append(q)
        }
        make(HKQuantityType(.heartRate), bpm) { [weak self] v in self?.hrValues.append(contentsOf: v) }
        make(HKQuantityType(.activeEnergyBurned), .kilocalorie()) { [weak self] v in self?.kcalTotal += v.reduce(0, +) }
    }

    private func took(_ values: [Double], _ add: @Sendable ([Double]) -> Void) {
        guard !values.isEmpty else { return }
        lock.lock()
        add(values)
        let h = hrValues
        let kcal = Int(kcalTotal.rounded())
        lock.unlock()
        guard let last = h.last else { return }
        onVitals?(Int(last.rounded()), Int((h.reduce(0, +) / Double(h.count)).rounded()), Int((h.max() ?? 0).rounded()), Int((h.min() ?? 0).rounded()), kcal)
    }

    private func stopQueries() { queries.forEach { store.stop($0) }; queries = [] }

    /// Пульс «вытягиванием»: раз в 5 секунд берём последний сэмпл из «Здоровья».
    /// Push-запрос с начала тренировки в фоне молчит, а часы пишут пульс в «Здоровье» постоянно —
    /// без этого на телефоне пульс оставался нулём.
    private var lastPoll = Date.distantPast
    func pollHR() {
        guard alive, Date().timeIntervalSince(lastPoll) >= 5 else { return }
        lastPoll = Date()
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let pred = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-600), end: nil)
        let q = HKSampleQuery(sampleType: HKQuantityType(.heartRate), predicate: pred, limit: 1,
                              sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { [weak self] _, samples, _ in
            guard let self, let s = samples?.first as? HKQuantitySample else { return }
            self.took([s.quantity.doubleValue(for: bpm)]) { [weak self] v in self?.hrValues.append(contentsOf: v) }
        }
        store.execute(q)
    }

    override var isAlive: Bool { alive && (mirrored != nil || true) }

    override func end(save: Bool) {
        alive = false; closedWorkout = current()
        lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи")
        mirrored?.end(); mirrored = nil
        stopQueries()
    }
    func workoutSession(_ ws: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        real = tf("зеркало: %@", to.rawValue)
        if to == .ended { alive = false; mirrored = nil }
    }
    func workoutSession(_ ws: HKWorkoutSession, didFailWithError error: Error) {}
}
