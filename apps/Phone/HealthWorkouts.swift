import Foundation
import HealthKit
import TurnikEngine

/// Тренировки из «Здоровья», сделанные не в Turnik: велосипед, бег, плавание и всё остальное, что записали часы или другое приложение.
/// Попадают в дневник, прогресс и серию как обычные записи; в такой день напоминание не приходит.
@MainActor
final class HealthWorkouts {
    static let shared = HealthWorkouts()
    private let store = HKHealthStore()
    private var busy = false
    private var observer: HKObserverQuery?

    /// Отправленные; при выходе стирается (`OfflineStore.clear`). Удалённая из дневника запись сама не возвращается.
    static let sentKey = "health.workouts.sent"
    private static var sent: Set<UUID> {
        get { Set((UserDefaults.standard.stringArray(forKey: sentKey) ?? []).compactMap(UUID.init(uuidString:))) }
        set { UserDefaults.standard.set(newValue.map(\.uuidString), forKey: sentKey) }
    }

    private static let baseDistances: [HKQuantityTypeIdentifier] = [.distanceCycling, .distanceWalkingRunning, .distanceSwimming]
    /// Расстояния по видам спорта: лыжи, гребля, коньки, сплав (кроме горных лыж — с iOS 18).
    private static var distances: [HKQuantityTypeIdentifier] {
        var d = baseDistances + [.distanceDownhillSnowSports]
        if #available(iOS 18.0, *) { d += [.distanceCrossCountrySkiing, .distanceRowing, .distanceSkatingSports, .distancePaddleSports] }
        return d
    }
    static var wantedTypes: Set<HKObjectType> { readTypes(distances) }

    private static func readTypes(_ distances: [HKQuantityTypeIdentifier]) -> Set<HKObjectType> {
        Set([HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned), HKQuantityType(.heartRate)] + distances.map { HKQuantityType($0) })
    }
    private var available: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["TURNIK_NO_HEALTH"] != nil { return false }   // прогоны в симуляторе: без системного окна
        #endif
        return HKHealthStore.isHealthDataAvailable()
    }

    /// При запуске: «Здоровье» будит приложение, когда появилась новая тренировка, — напоминание снимается, даже если Turnik не открывали.
    func observe() {
        guard available, observer == nil, TokenStore.token != nil else { return }
        let q = HKObserverQuery(sampleType: .workoutType(), predicate: nil) { _, done, _ in
            nonisolated(unsafe) let done = done
            Task { @MainActor in
                await HealthWorkouts.shared.sync(ask: false)
                await Reminders.sync()
                done()
            }
        }
        observer = q
        store.execute(q)
        store.enableBackgroundDelivery(for: .workoutType(), frequency: .immediate) { ok, e in Diag.log("health workouts background ok=\(ok) error=\(e?.localizedDescription ?? "-")") }
    }

    /// Приложение открыли: у кого «Здоровье» уже подключено, доступ к тренировкам спрашивается один раз, и не посреди тренировки.
    func opened(playing: Bool) async {
        let ask = playing ? false : await ActivitySync.shared.connected()
        await sync(ask: ask)
    }

    /// Прочитать последние 120 дней и дописать в дневник то, чего там ещё нет. `ask` — можно показать окно доступа (система спросит один раз).
    func sync(ask: Bool) async {
        guard available, !busy, TokenStore.token != nil else { return }
        busy = true; defer { busy = false }
        // Доступ судим по прежнему набору: новые расстояния не должны останавливать фоновое чтение у тех, кто уже разрешил.
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: Self.readTypes(Self.baseDistances))
        let wanted = Self.wantedTypes
        if status != .unnecessary {
            guard ask, (try? await store.requestAuthorization(toShare: [], read: wanted)) != nil else { Diag.log("health workouts: no access asked=\(ask) status=\(status?.rawValue ?? -1)"); return }
        } else if ask {
            try? await store.requestAuthorization(toShare: [], read: wanted)   // система спросит только то, чего ещё не спрашивала
        }
        observe()
        let from = Calendar.current.date(byAdding: .day, value: -120, to: Date()) ?? Date()
        let all = await read(since: from).filter { !Self.own($0.sourceRevision.source.bundleIdentifier) }   // свои тренировки уже в дневнике
        guard !all.isEmpty, let rows = try? await API.shared.history() else { Diag.log("health workouts: found=\(all.count), nothing to do"); return }   // без дневника не узнать, что уже записано
        let found = all.map { OutsideWorkout(id: $0.uuid, start: $0.startDate, end: $0.endDate, seconds: Int($0.duration.rounded()), gym: Self.gym.contains($0.workoutActivityType)) }
        // То, что уже на сервере (например, приложение переставили), второй раз не считается.
        let onServer = Set(rows.compactMap { $0.clientKey.flatMap(UUID.init(uuidString:)) })
        let taken = rows.map { (start: $0.startedAt, end: $0.startedAt.addingTimeInterval(Double($0.durationSec))) }
        var added = false
        for w in outsideToSave(found, sent: Self.sent.union(onServer), taken: taken) {
            guard let k = all.first(where: { $0.uuid == w.id }), let body = body(k, seconds: w.seconds) else { continue }
            do { try await Net.submit(body); Self.sent.insert(w.id); added = true }
            catch { Diag.log("health workout not sent: \(error)"); break }   // останется в «Здоровье», попробуем в следующий раз
        }
        Diag.log("health workouts: found=\(all.count) diary=\(rows.count) added=\(added)")
        if added { NotificationCenter.default.post(name: .turnikHistoryChanged, object: nil) }
    }

    private static let gym: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining, .highIntensityIntervalTraining, .coreTraining, .crossTraining]

    /// Записано самим Turnik: телефон, часы, отладочная сборка.
    private static func own(_ bundle: String) -> Bool { ["net.dieza.turnik", "net.dieza.turnik2"].contains { bundle == $0 || bundle.hasPrefix($0 + ".") } }

    private func read(since: Date) async -> [HKWorkout] {
        await withCheckedContinuation { cont in
            store.execute(HKSampleQuery(sampleType: .workoutType(), predicate: HKQuery.predicateForSamples(withStart: since, end: nil), limit: HKObjectQueryNoLimit,
                                        sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, _ in
                cont.resume(returning: (s as? [HKWorkout]) ?? [])
            })
        }
    }

    private func body(_ w: HKWorkout, seconds: Int) -> Data? {
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var title = Self.name(w.workoutActivityType)
        let meters = Self.distances.compactMap { w.statistics(for: HKQuantityType($0))?.sumQuantity()?.doubleValue(for: .meter()) }.max() ?? 0
        if meters >= 1000 { title += " · " + tf("%@ км", (meters / 1000).formatted(.number.precision(.fractionLength(0...1)).locale(AppLang.locale))) }
        else if meters >= 25 { title += " · " + tf("%@ м", Int(meters.rounded())) }
        var b: [String: Any] = ["clientKey": w.uuid.uuidString, "status": "finished", "startedAt": iso.string(from: w.startDate), "finishedAt": iso.string(from: w.endDate),
                                "durationSec": seconds, "planVersion": 1, "deviceOrigin": "phone", "title": title, "exercises": [Any](), "events": [Any]()]
        if let k = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()), k >= 1 { b["kcal"] = Int(k.rounded()) }
        let bpm = HKUnit.count().unitDivided(by: .minute())
        if let h = w.statistics(for: HKQuantityType(.heartRate)), let a = h.averageQuantity()?.doubleValue(for: bpm), let mx = h.maximumQuantity()?.doubleValue(for: bpm),
           let mn = h.minimumQuantity()?.doubleValue(for: bpm), mn >= 30, mx <= 240 {
            b["hrAvg"] = Int(a.rounded()); b["hrMax"] = Int(mx.rounded()); b["hrMin"] = Int(mn.rounded())
        }
        return try? JSONSerialization.data(withJSONObject: b)
    }

    private static func name(_ t: HKWorkoutActivityType) -> String {
        switch t {
        case .cycling, .handCycling: tr("Велосипед")
        case .running: tr("Бег")
        case .walking: tr("Ходьба")
        case .hiking: tr("Поход")
        case .swimming: tr("Плавание")
        case .traditionalStrengthTraining, .functionalStrengthTraining: tr("Силовая тренировка")
        case .coreTraining: tr("Тренировка пресса")
        case .highIntensityIntervalTraining: tr("Интервальная тренировка")
        case .yoga: tr("Йога")
        case .pilates: tr("Пилатес")
        case .flexibility, .cooldown: tr("Растяжка")
        case .rowing: tr("Гребля")
        case .elliptical: tr("Эллипс")
        case .stairClimbing, .stairs, .stepTraining: tr("Лестница")
        case .jumpRope: tr("Скакалка")
        case .crossCountrySkiing, .downhillSkiing: tr("Лыжи")
        case .snowboarding: tr("Сноуборд")
        case .skatingSports: tr("Коньки и ролики")
        case .boxing, .kickboxing, .martialArts, .wrestling: tr("Единоборства")
        case .soccer: tr("Футбол")
        case .basketball: tr("Баскетбол")
        case .volleyball: tr("Волейбол")
        case .tennis, .tableTennis, .badminton, .squash: tr("Ракетка")
        case .climbing: tr("Скалолазание")
        case .cardioDance, .socialDance: tr("Танцы")
        default: tr("Тренировка из «Здоровья»")
        }
    }
}

extension Notification.Name {
    /// В дневнике появились записи, сделанные не на этом экране.
    static let turnikHistoryChanged = Notification.Name("turnik.historyChanged")
}
