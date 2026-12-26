import HealthKit
import TurnikEngine

/// Основной сеанс HealthKit на часах (WWDC23 10023): часы собирают пульс и калории, iPhone получает зеркало.
final class PlatformHealth: HealthFlag, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate, @unchecked Sendable {
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var saveOnEnd = false
    /// `end()` уже отправлен сеансу: повторный вызов до подтверждения `.ended` даёт ошибку «Unable to perform end from state Ended».
    private var ending = false
    var onChange: (@Sendable () -> Void)?
    /// Сеанс жив: если приложение умрёт, при следующем запуске вернуть тот же сеанс, а не начинать второй.
    private static let liveKey = "hk.session.live"
    private var recovering = false
    /// Новую тренировку попросили, пока прежний сеанс ещё закрывается.
    private var restart = false

    override func sendRemote(_ data: Data) { session?.sendToRemoteWorkoutSession(data: data) { _, _ in } }

    override func setPaused(_ paused: Bool) {
        guard let s = session else { return }
        if paused, s.state == .running { s.pause() } else if !paused, s.state == .paused { s.resume() }
    }
    func workoutSession(_ ws: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) { data.forEach { onRemote?($0) } }

    override func start() {
        guard session == nil else { restart = ending; return }
        guard HKHealthStore.isHealthDataAvailable() else { real = tr("HealthKit недоступен"); return }
        let types: Set<HKSampleType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        store.requestAuthorization(toShare: [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned)], read: types) { [weak self] ok, err in
            Diag.log("watch health auth ok=\(ok) error=\(err?.localizedDescription ?? "-")")
            if !ok { self?.real = tf("доступ отклонён: %@", err?.localizedDescription ?? "-") }
            self?.begin()
        }
    }

    private func begin() {
        guard session == nil, !recovering else { return }
        guard UserDefaults.standard.bool(forKey: Self.liveKey) else { return create() }
        recovering = true
        store.recoverActiveWorkoutSession { [weak self] s, error in
            Diag.log("watch session recovery found=\(s != nil) error=\(error?.localizedDescription ?? "-")")
            DispatchQueue.main.async {
                guard let self else { return }
                self.recovering = false
                guard let s, s.state != .ended else { if self.alive { self.create() }; return }
                self.attach(s)
                if !self.alive { self.alive = true; self.end(save: self.saveOnEnd) }   // пока искали, тренировку закрыли
            }
        }
    }

    private func create() {
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .traditionalStrengthTraining
        cfg.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            attach(s)
            Diag.log("watch session created")
            let t = Date()
            s.startActivity(with: t)
            real = tf("запуск auth=%@", store.authorizationStatus(for: HKObjectType.workoutType()).rawValue)
            builder?.beginCollection(withStart: t) { _, _ in }
        } catch { Diag.log("watch session failed \(error)"); alive = false; real = tf("не создан: %@", error.localizedDescription) }   // иначе повторный запуск невозможен
    }

    /// Подключить сеанс (новый или восстановленный): сборщик, делегаты, источник данных и зеркало на телефон.
    private func attach(_ s: HKWorkoutSession) {
        let b = s.associatedWorkoutBuilder()
        b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: s.workoutConfiguration)
        s.delegate = self; b.delegate = self
        session = s; builder = b
        UserDefaults.standard.set(true, forKey: Self.liveKey)
        Task {
            do { try await s.startMirroringToCompanionDevice(); Diag.log("mirroring ok"); self.onLinked?() }
            catch { Diag.log("mirroring failed \(error)") }
        }
    }

    override func retry() {
        guard alive, !ending, !recovering else { return }
        guard let s = session else { begin(); return }
        // Сеанс жив, а замеров нет: заново подключаем датчик и зеркало.
        builder?.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: s.workoutConfiguration)
        Task { do { try await s.startMirroringToCompanionDevice(); Diag.log("mirroring again ok"); self.onLinked?() } catch { Diag.log("mirroring again failed \(error)") } }
    }

    override func end(save: Bool) {
        saveOnEnd = save
        closedWorkout = current()
        guard let s = session else { alive = false; lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи"); return }
        alive = false
        lastEnd = save ? tr("закрыт с записью") : tr("закрыт без записи")
        guard !ending, s.state == .running || s.state == .paused else { return }
        ending = true
        s.end()
    }

    func workoutSession(_ ws: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
        real = (real.hasPrefix(tr("запуск")) || real.contains("→") ? real + "→" : "") + "\(from.rawValue)>\(to.rawValue)"
        Diag.log("watch session state \(from.rawValue)>\(to.rawValue)")
        guard to == .ended, let b = builder else { return }
        if alive, !ending { restart = true }   // закрылся не по нашей просьбе, а тренировка идёт: поднять новый
        b.endCollection(withEnd: date) { [weak self] _, _ in
            guard let self else { return }
            if self.saveOnEnd { b.finishWorkout { _, _ in } } else { b.discardWorkout() }
            self.session = nil; self.builder = nil; self.ending = false
            UserDefaults.standard.set(false, forKey: Self.liveKey)
            if self.restart { self.restart = false; self.alive = true; self.begin() }
        }
    }
    // MARK: показатели
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let hrStat = workoutBuilder.statistics(for: HKQuantityType(.heartRate))
        let kcalStat = workoutBuilder.statistics(for: HKQuantityType(.activeEnergyBurned))
        func v(_ q: HKQuantity?, _ u: HKUnit) -> Int { Int((q?.doubleValue(for: u) ?? 0).rounded()) }
        Diag.log("pulse arrived \(Date().timeIntervalSince1970) bpm \(Int((hrStat?.mostRecentQuantity()?.doubleValue(for: bpm) ?? 0).rounded())) measured \(hrStat?.mostRecentQuantityDateInterval()?.end.timeIntervalSince1970 ?? 0)")
        // Расход обновляется и без нового пульса, поэтому пульс идёт вместе со временем замера: свежесть решает экран.
        onVitals?(v(hrStat?.mostRecentQuantity(), bpm), v(hrStat?.averageQuantity(), bpm), v(hrStat?.maximumQuantity(), bpm),
                  v(hrStat?.minimumQuantity(), bpm), v(kcalStat?.sumQuantity(), .kilocalorie()),
                  hrStat?.mostRecentQuantityDateInterval()?.end ?? .distantPast)
    }

    func workoutSession(_ ws: HKWorkoutSession, didFailWithError error: Error) { Diag.log("watch session error \(error)"); real += tf(" ошибка: %@", error.localizedDescription) }
}
