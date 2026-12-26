import Foundation
import HealthKit

/// Шаги и активные калории из «Здоровья» → сервер (`POST /v1/activity`) и обратно для колец календаря.
/// Доступ запрашивается только по нажатию на строку «Apple Health» в профиле; пока доступ не выдан, ничего не читаем.
@MainActor
final class ActivitySync: ObservableObject {
    static let shared = ActivitySync()
    struct Day: Decodable, Equatable { var steps: Int; var calories: Int }
    @Published private(set) var days: [String: Day] = [:]
    @Published private(set) var stepGoal = 10000

    private let store = HKHealthStore()
    private var weighing = false
    private var types: Set<HKQuantityType> {
        Set([HKQuantityType.quantityType(forIdentifier: .stepCount), HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)].compactMap { $0 })
    }
    static var available: Bool { HKHealthStore.isHealthDataAvailable() }

    static func key(_ d: Date) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// Диалог доступа (по нажатию) и первая отправка.
    func connect() async {
        guard Self.available else { return }
        do { try await store.requestAuthorization(toShare: [], read: types) } catch { return }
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
        if await asked() { await push() }
        await pull()
    }

    private func pull() async {
        struct R: Decodable { var days: [String: Day]; var stepGoal: Int }
        guard let data = try? await API.shared.get("v1/activity"), let r = try? JSONDecoder().decode(R.self, from: data) else { return }
        days = r.days; stepGoal = r.stepGoal
    }

    private func push() async {
        let cal = Calendar.current
        let end = cal.startOfDay(for: Date()).addingTimeInterval(86400)
        guard let start = cal.date(byAdding: .day, value: -119, to: cal.startOfDay(for: Date())) else { return }
        async let steps = daily(.stepCount, unit: .count(), from: start, to: end)
        async let kcal = daily(.activeEnergyBurned, unit: .kilocalorie(), from: start, to: end)
        let (s, k) = await (steps, kcal)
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
