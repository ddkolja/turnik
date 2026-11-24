import Foundation
import HealthKit

/// Сеанс тренировки HealthKit.
///
/// Зачем он нужен, кроме калорий: пока сеанс идёт, часы считают приложение
/// «тренировочным». Поднял руку — возвращается экран тренировки, а не циферблат.
/// Именно этого и не хватало: с брусьев не нужно ничего искать, часы сами
/// показывают, что идёт занятие. Плюс приложение не засыпает и держит датчики.
@MainActor
final class WorkoutSessionManager: NSObject, ObservableObject {
    static let shared = WorkoutSessionManager()

    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    /// Активные калории от самих часов, а не расчёт по времени.
    @Published var calories: Int = 0
    @Published var heartRate: Int = 0
    /// СКОЛЬКО ПРОБЕЖАЛ/ПРОШЁЛ ЗА ТРЕНИРОВКУ, метры.
    /// Заказано 24.11.2026: «нажал кнопку — пошёл отсчёт; пробежал две минуты —
    /// показать, сколько пробежал». Меряют часы, а не расчёт по времени.
    @Published var distanceM: Int = 0
    @Published var running = false
    /// Замеры пульса за текущий сеанс: [мс от 1970, удары в минуту] — для графика на телефоне и в истории.
    /// НЕ @Published нарочно: этот массив никто не рисует, а пополняется он по нескольку раз
    /// в секунду. Пока он был наблюдаемым, каждый замер перерисовывал весь экран тренировки —
    /// часы клинило прямо во время подхода.
    var hrSamples: [[Double]] = []

    private override init() { super.init() }

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set = [HKQuantityType.workoutType()]
        let read: Set = [
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.heartRate),
            HKQuantityType(.distanceWalkingRunning),
            HKObjectType.activitySummaryType(),
        ]
        try? await store.requestAuthorization(toShare: share, read: read)
    }

    func start() {
        guard HKHealthStore.isHealthDataAvailable(), session == nil else { return }
        hrSamples = []
        distanceM = 0
        let cfg = HKWorkoutConfiguration()
        // Работа на турнике и брусьях — это функциональная силовая
        cfg.activityType = .functionalStrengthTraining
        cfg.locationType = .outdoor

        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            let src = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            // РАССТОЯНИЕ СОБИРАЕМ ОТДЕЛЬНО. Наш вид занятия — силовая, и сама по себе
            // она расстояние не меряет. Но бег бывает и внутри тренировки, и отдельной
            // тренировкой, поэтому просим датчик считать его всегда: лишним не будет,
            // а без этой строки «сколько пробежал» взять неоткуда.
            src.enableCollection(for: HKQuantityType(.distanceWalkingRunning), predicate: nil)
            b.dataSource = src
            s.delegate = self
            b.delegate = self
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            session = s
            builder = b
            running = true

            // ЗЕРКАЛЬНЫЙ СЕАНС: ТЕЛЕФОН ПЕРЕСТАЁТ ЗАМЕРЗАТЬ В КАРМАНЕ.
            //
            // Это корень почти всех поломок связки. Телефон у нас — окно браузера, и iOS
            // замораживает его, едва он оказался в кармане: отсчёт встаёт, сообщения не
            // доходят. Чтобы это прикрыть, часам дали собственную копию плана и право
            // идти самим — отсюда вторая копия, споры о номерах шагов, откат назад
            // и ранний итог.
            //
            // Документация Apple (watchOS 10): «Вызовите этот метод в приложении watchOS,
            // чтобы начать зеркальный тренировочный сеанс в приложении-спутнике на iOS.
            // Если приложение на iOS не запущено, система поднимет его в фоне».
            // Пока сеанс идёт, система держит приложение на телефоне живым — а значит
            // угадывать часам больше незачем.
            //
            // Если не вышло (старая watchOS, нет спутника) — ничего не ломается:
            // часы ведут занятие как прежде.
            if #available(watchOS 10.0, *) {
                s.startMirroringToCompanionDevice { ok, err in
                    if !ok { NSLog("Зеркальный сеанс не начался: \(err?.localizedDescription ?? "")") }
                }
            }
        } catch {
            NSLog("Workout session: \(error.localizedDescription)")
        }
    }

    /// Когда последний раз пришёл замер пульса. По нему видно, что датчик молчит.
    var lastSampleAt: Date? {
        guard let t = hrSamples.last?.first else { return nil }
        return Date(timeIntervalSince1970: t / 1000)
    }

    /// ПОДНЯТЬ СЕАНС ЗАНОВО. Кнопка «включить» на часах, когда пульс перестал писаться.
    /// Закрываем старый сеанс без записи в «Здоровье» (тренировку пишет телефон)
    /// и сразу открываем новый — датчик снова начинает мерить часто.
    func restart() {
        end(save: false)
        start()
    }

    func pause() { session?.pause() }
    func resume() { session?.resume() }

    /// save: false — тренировку вёл телефон, и в «Здоровье» её записывает он сам.
    /// Иначе там появлялся бы дубль.
    func end(save: Bool = true) {
        guard let s = session, let b = builder else { return }
        let now = Date()
        s.end()
        b.endCollection(withEnd: now) { _, _ in
            if save { b.finishWorkout { _, _ in } } else { b.discardWorkout() }
        }
        session = nil
        builder = nil
        running = false
    }
}

extension WorkoutSessionManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState,
                                    from: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) {}
}

extension WorkoutSessionManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ b: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ b: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        for t in types {
            guard let q = t as? HKQuantityType, let stat = b.statistics(for: q) else { continue }
            if q == HKQuantityType(.distanceWalkingRunning) {
                let v = stat.sumQuantity()?.doubleValue(for: .meter()) ?? 0
                Task { @MainActor in self.distanceM = Int(v.rounded()) }
            } else if q == HKQuantityType(.activeEnergyBurned) {
                let v = stat.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                Task { @MainActor in self.calories = Int(v.rounded()) }
            } else if q == HKQuantityType(.heartRate) {
                let unit = HKUnit.count().unitDivided(by: .minute())
                let v = stat.mostRecentQuantity()?.doubleValue(for: unit) ?? 0
                Task { @MainActor in
                    self.heartRate = Int(v.rounded())
                    guard v > 0 else { return }
                    self.hrSamples.append([Date().timeIntervalSince1970 * 1000, v.rounded()])
                    if self.hrSamples.count > 6000 { self.hrSamples.removeFirst(self.hrSamples.count - 6000) }
                }
            }
        }
    }
}
