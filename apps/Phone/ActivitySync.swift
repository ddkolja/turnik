import CoreMotion
import Foundation
import HealthKit
import TurnikEngine
import WidgetKit

/// Шаги и активные калории из «Здоровья» → сервер (`POST /v1/activity`) и обратно для колец календаря.
/// Доступ запрашивается только по нажатию на строку «Apple Health» в профиле; пока доступ не выдан, ничего не читаем.
@MainActor
final class ActivitySync: ObservableObject {
    static let shared = ActivitySync()
    struct Day: Decodable, Equatable { var steps: Int; var calories: Int }
    @Published private(set) var days: [String: Day] = [:]
    @Published private(set) var stepGoal = 10000
    /// Последние 30 дней прямо из «Здоровья» этого телефона и сегодняшний день с его датчика: видно сразу и без сети.
    @Published private(set) var health: [String: StepDay] = [:]
    @Published private(set) var sensor: (key: String, day: StepDay)?
    private let pedometer = CMPedometer()

    private let store = HKHealthStore()
    private var weighing = false
    private var types: Set<HKQuantityType> {
        Set([HKQuantityType.quantityType(forIdentifier: .stepCount), HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)].compactMap { $0 })
    }
    static var available: Bool { HKHealthStore.isHealthDataAvailable() }
    /// Что нужно экрану шагов. Отдельно от `types`: новые строки доступа не должны выглядеть как «Здоровье не подключено».
    private var stepTypes: Set<HKQuantityType> {
        types.union([HKQuantityType(.distanceWalkingRunning), HKQuantityType(.flightsClimbed)])
    }
    private static var quiet: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["TURNIK_NO_HEALTH"] != nil   // прогоны в симуляторе: без системных окон
        #else
        return false
        #endif
    }

    /// Что показывать за день: большее из «Здоровья», датчика и сервера (после переустановки или без доступа).
    func day(_ key: String) -> StepDay {
        var d = health[key] ?? StepDay()
        d = d.merged(with: StepDay(steps: days[key]?.steps ?? 0, kcal: days[key]?.calories ?? 0))
        if let s = sensor, s.key == key { d = d.merged(with: s.day) }
        return d
    }

    /// Открыли «Шаги»: спросить доступ к тому, чего ещё не спрашивали, и начать считать.
    func openSteps() async {
        if Self.available, !Self.quiet { try? await store.requestAuthorization(toShare: [], read: stepTypes) }
        startSensor()
        await readHealth()
    }

    /// Датчик iPhone: шаги с полуночи, обновляются на ходу. Повторный вызов перезапускает отсчёт (наступил новый день).
    func startSensor() {
        guard !Self.quiet, CMPedometer.isStepCountingAvailable() else { return }
        pedometer.stopUpdates()
        let from = Calendar.current.startOfDay(for: Date()), key = Self.key(from)
        pedometer.startUpdates(from: from) { @Sendable data, _ in
            guard let data else { return }
            let d = StepDay(steps: data.numberOfSteps.intValue, meters: data.distance.map { Int($0.doubleValue.rounded()) } ?? 0,
                            floors: data.floorsAscended?.intValue ?? 0)
            Task { @MainActor in ActivitySync.shared.sensor = (key, d); ActivitySync.shared.publishToWidget() }
        }
    }

    /// Уже разрешённое движение читается без окна — для строки в профиле.
    func startSensorIfAllowed() {
        if CMPedometer.authorizationStatus() == .authorized { startSensor() }
    }

    func readHealth() async {
        guard Self.available, !Self.quiet else { return }
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        guard let from = cal.date(byAdding: .day, value: -29, to: today), let to = cal.date(byAdding: .day, value: 1, to: today) else { return }
        async let steps = daily(.stepCount, unit: .count(), from: from, to: to)
        async let meters = daily(.distanceWalkingRunning, unit: .meter(), from: from, to: to)
        async let floors = daily(.flightsClimbed, unit: .count(), from: from, to: to)
        async let kcal = daily(.activeEnergyBurned, unit: .kilocalorie(), from: from, to: to)
        let (s, m, f, k) = await (steps, meters, floors, kcal)
        health = Dictionary(uniqueKeysWithValues: Set(s.keys).union(m.keys).union(f.keys).union(k.keys).map {
            ($0, StepDay(steps: Int(s[$0] ?? 0), meters: Int((m[$0] ?? 0).rounded()), floors: Int(f[$0] ?? 0), kcal: Int((k[$0] ?? 0).rounded())))
        })
        publishToWidget()
    }

    private var published = (steps: -1, goal: -1, at: Date.distantPast)
    /// Оставить виджетам число за сегодня и цель; перерисовку просим не чаще раза в минуту.
    func publishToWidget() {
        let steps = day(Self.key(Date())).steps
        guard steps != published.steps || stepGoal != published.goal else { return }
        let d = UserDefaults(suiteName: "group.net.dieza.turnik")
        d?.set(steps, forKey: "stepsToday"); d?.set(Date(), forKey: "stepsAt"); d?.set(stepGoal, forKey: "stepGoal")
        guard stepGoal != published.goal || Date().timeIntervalSince(published.at) > 60 else { return }
        published = (steps, stepGoal, Date())
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Шаги за сегодня по часам — для графика «День».
    func hourlyToday() async -> [(hour: Date, steps: Int)] {
        guard Self.available, !Self.quiet, let type = HKQuantityType.quantityType(forIdentifier: .stepCount) else { return [] }
        let from = Calendar.current.startOfDay(for: Date()), to = Date()
        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to),
                                                options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(hour: 1))
            q.initialResultsHandler = { _, res, _ in
                var out: [(hour: Date, steps: Int)] = []
                res?.enumerateStatistics(from: from, to: to) { st, _ in
                    out.append((st.startDate, Int(st.sumQuantity()?.doubleValue(for: .count()) ?? 0)))
                }
                cont.resume(returning: out)
            }
            store.execute(q)
        }
    }

    static func key(_ d: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Диалог доступа (по нажатию) и первая отправка.
    func connect() async {
        guard Self.available else { return }
        // Один лист доступа на всё: второй запрос сразу после первого система не показывает, и тренировки оставались без доступа.
        do { try await store.requestAuthorization(toShare: [], read: HealthWorkouts.wantedTypes.union(types.map { $0 as HKObjectType })) } catch { return }
        await refresh()
    }

    /// Уже ли спрашивали доступ: если нет — молча ничего не делаем (в эмуляторе и до нажатия).
    private func asked() async -> Bool {
        guard Self.available else { return false }
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: types)
        return status == .unnecessary
    }

    /// «Здоровье» уже подключали — шаги или вес.
    func connected() async -> Bool {
        guard Self.available else { return false }
        if await asked() { return true }
        return (try? await store.statusForAuthorizationRequest(toShare: [], read: [HKQuantityType(.bodyMass)])) == .unnecessary
    }

    /// Прочитать 120 дней из «Здоровья», отправить, затем забрать с сервера для календаря.
    func refresh() async {
        startSensorIfAllowed()
        await readHealth()
        if await asked() { await push() }
        await pull()
    }

    private func pull() async {
        struct R: Decodable { var days: [String: Day]; var stepGoal: Int }
        guard let data = try? await API.shared.get("v1/activity"), let r = try? JSONDecoder().decode(R.self, from: data) else { return }
        days = r.days; stepGoal = r.stepGoal
        publishToWidget()
    }

    private func push() async {
        let cal = Calendar.current
        let end = cal.startOfDay(for: Date()).addingTimeInterval(86400)
        guard let start = cal.date(byAdding: .day, value: -119, to: cal.startOfDay(for: Date())) else { return }
        async let steps = daily(.stepCount, unit: .count(), from: start, to: end)
        async let kcal = daily(.activeEnergyBurned, unit: .kilocalorie(), from: start, to: end)
        var (s, k) = await (steps, kcal)
        // Датчик телефона знает о сегодняшних шагах раньше «Здоровья».
        if let live = sensor, live.day.steps > Int(s[live.key] ?? 0) { s[live.key] = Double(live.day.steps) }
        let rows = Set(s.keys).union(k.keys).sorted().map { ["date": $0, "steps": Int(s[$0] ?? 0), "calories": Int(k[$0] ?? 0)] as [String: Any] }
        guard !rows.isEmpty, let body = try? JSONSerialization.data(withJSONObject: ["days": rows]) else { return }
        _ = try? await API.shared.send("POST", "v1/activity", body: body)
    }

    /// Умные весы (Xiaomi и другие) пишут вес в «Здоровье»: новое взвешивание само уходит в дневник веса.
    /// `ask` — человек нажал сам: можно спросить доступ и отправить последнее ещё раз. nil — данных нет или доступ не выдан.
    @discardableResult
    func importWeight(ask: Bool = false) async throws -> Double? {
        guard Self.available, !weighing, let type = HKQuantityType.quantityType(forIdentifier: .bodyMass) else { return nil }
        weighing = true; defer { weighing = false }
        if ask { try await store.requestAuthorization(toShare: [], read: [type]) }
        else { guard (try? await store.statusForAuthorizationRequest(toShare: [], read: [type])) == .unnecessary else { return nil } }
        let last: (kg: Double, at: Date)? = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, res, _ in
                cont.resume(returning: (res?.first as? HKQuantitySample).map { (($0.quantity.doubleValue(for: .gramUnit(with: .kilo)) * 10).rounded() / 10, $0.endDate) })
            }
            store.execute(q)
        }
        guard let last else { return nil }
        // Одно взвешивание отправляется один раз: удалённая из дневника запись сама не вернётся.
        if !ask, last.at.timeIntervalSince1970 <= UserDefaults.standard.double(forKey: Self.weightKey) { return nil }
        try await API.shared.addWeight(last.kg, at: last.at)
        UserDefaults.standard.set(last.at.timeIntervalSince1970, forKey: Self.weightKey)
        return last.kg
    }
    /// Момент последнего отправленного взвешивания; при выходе стирается (`OfflineStore.clear`) — у другой учётки свой дневник.
    private static let weightKey = "health.weight.sentAt"

    private func daily(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async -> [String: Double] {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return [:] }
        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: from, end: to),
                                                options: .cumulativeSum, anchorDate: from, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, res, _ in
                var out: [String: Double] = [:]
                res?.enumerateStatistics(from: from, to: to) { st, _ in
                    if let v = st.sumQuantity()?.doubleValue(for: unit), v > 0 { out[ActivitySync.key(st.startDate)] = v }
                }
                cont.resume(returning: out)
            }
            store.execute(q)
        }
    }
}
