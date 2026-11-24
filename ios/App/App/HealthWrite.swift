import Foundation
import Capacitor
import HealthKit

/// Запись тренировок в «Здоровье».
///
/// Плагин capacitor-health умеет только читать. Поэтому пройденные тренировки
/// никогда не попадали в Здоровье: их не было ни в кольцах активности, ни в списке
/// тренировок на айфоне. Здесь — своя запись: сеанс с типом «функциональная силовая»,
/// временем начала и конца и активными калориями.
@objc(HealthWritePlugin)
public class HealthWritePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "HealthWritePlugin"
    public let jsName = "HealthWrite"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "available", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestWrite", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "saveWorkout", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startWatchWorkout", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestRead", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "vitals", returnType: CAPPluginReturnPromise),
    ]

    private let store = HKHealthStore()
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        return iso.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }

    @objc func available(_ call: CAPPluginCall) {
        call.resolve(["available": HKHealthStore.isHealthDataAvailable()])
    }

    /// Разрешение именно на ЗАПИСЬ: тренировки и активные калории.
    @objc func requestWrite(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else {
            call.resolve(["granted": false]); return
        }
        let share: Set<HKSampleType> = [
            HKObjectType.workoutType(),
            HKQuantityType(.activeEnergyBurned),
        ]
        store.requestAuthorization(toShare: share, read: []) { ok, err in
            call.resolve(["granted": ok, "error": err?.localizedDescription ?? ""])
        }
    }

    /// ЗАПУСК ПРИЛОЖЕНИЯ НА ЧАСАХ С ТЕЛЕФОНА.
    ///
    /// Единственный способ, которым Apple разрешает поднять программу на часах:
    /// телефон открывает тренировочный сеанс, и часы сами выводят на экран наше
    /// приложение. Так это работает у MapMyRide и Strava. Просто «разбудить»
    /// чужое приложение на часах нельзя ничем другим.
    @objc func startWatchWorkout(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else {
            call.resolve(["started": false, "reason": "Здоровье недоступно"]); return
        }
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .functionalStrengthTraining
        cfg.locationType = .outdoor

        // Разрешение здесь НЕ спрашиваем. Для запуска приложения на часах оно не нужно,
        // а запрос при каждом старте тренировки выводил окно «Здоровья» снова и снова.
        store.startWatchApp(with: cfg) { ok, err in
            call.resolve(["started": ok, "reason": err?.localizedDescription ?? ""])
        }
    }

    /// РАЗРЕШЕНИЕ НА ЧТЕНИЕ пульса и активных калорий.
    ///
    /// Раньше приложение просило у «Здоровья» только запись (`read: []`) и поэтому не могло
    /// прочитать оттуда ничего. 23.11.2026 это стоило целой тренировки: пульс часы собрали,
    /// до телефона он не дошёл, а взять его из «Здоровья» было нечем.
    @objc func requestRead(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else {
            call.resolve(["granted": false]); return
        }
        let read: Set<HKObjectType> = [
            HKQuantityType(.heartRate),
            HKQuantityType(.activeEnergyBurned),
        ]
        store.requestAuthorization(toShare: [], read: read) { ok, err in
            call.resolve(["granted": ok, "error": err?.localizedDescription ?? ""])
        }
    }

    /// ПУЛЬС И АКТИВНЫЕ КАЛОРИИ ЗА ПРОМЕЖУТОК ВРЕМЕНИ.
    ///
    /// Это измерения самих часов, а не расчёт: watchOS пишет их в «Здоровье», пока идёт
    /// тренировочный сеанс, и они остаются там, даже если запись тренировки выброшена.
    /// Отсюда можно вернуть расход за уже прошедшую тренировку — настоящий, не выдуманный.
    /// startDate, endDate — ISO-строки.
    @objc func vitals(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else {
            call.reject("Здоровье недоступно на этом устройстве"); return
        }
        guard let start = date(call.getString("startDate")),
              let end = date(call.getString("endDate")), end > start else {
            call.reject("Некорректный промежуток времени"); return
        }
        let period = HKQuery.predicateForSamples(withStart: start, end: end, options: [.strictStartDate])
        let hrType = HKQuantityType(.heartRate)
        let bpmUnit = HKUnit.count().unitDivided(by: .minute())

        let hrQuery = HKSampleQuery(sampleType: hrType, predicate: period, limit: HKObjectQueryNoLimit,
                                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { [weak self] _, samples, err in
            guard let self else { return }
            if let err {
                call.reject(err.localizedDescription); return
            }
            var series: [[Double]] = []
            for s in (samples as? [HKQuantitySample] ?? []) {
                let bpm = s.quantity.doubleValue(for: bpmUnit)
                guard bpm > 0 else { continue }
                series.append([s.startDate.timeIntervalSince1970 * 1000, bpm.rounded()])
            }
            // Теперь активные калории за тот же промежуток — суммой
            let kcalType = HKQuantityType(.activeEnergyBurned)
            let sum = HKStatisticsQuery(quantityType: kcalType, quantitySamplePredicate: period,
                                        options: .cumulativeSum) { _, stats, _ in
                let kcal = stats?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                call.resolve([
                    "hrSeries": series,
                    "activeKcal": Int(kcal.rounded()),
                ])
            }
            self.store.execute(sum)
        }
        store.execute(hrQuery)
    }

    /// Записать пройденную тренировку.
    /// startDate, endDate — ISO-строки; calories — активные килокалории.
    @objc func saveWorkout(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else {
            call.reject("Здоровье недоступно на этом устройстве"); return
        }
        guard let start = date(call.getString("startDate")),
              let end = date(call.getString("endDate")), end > start else {
            call.reject("Некорректное время тренировки"); return
        }
        let kcal = call.getDouble("calories") ?? 0

        let cfg = HKWorkoutConfiguration()
        // Турник, брусья, своя масса — это функциональная силовая
        cfg.activityType = .functionalStrengthTraining
        cfg.locationType = .outdoor

        let builder = HKWorkoutBuilder(healthStore: store, configuration: cfg, device: .local())
        builder.beginCollection(withStart: start) { ok, err in
            guard ok else {
                call.reject(err?.localizedDescription ?? "Не удалось начать запись"); return
            }

            // Калории пишем одним образцом на всю тренировку — так их видит кольцо активности
            let finish = {
                builder.endCollection(withEnd: end) { ok2, err2 in
                    guard ok2 else {
                        call.reject(err2?.localizedDescription ?? "Не удалось закрыть запись"); return
                    }
                    builder.finishWorkout { workout, err3 in
                        if let err3 {
                            call.reject(err3.localizedDescription)
                        } else {
                            call.resolve(["saved": workout != nil])
                        }
                    }
                }
            }

            if kcal > 0 {
                let type = HKQuantityType(.activeEnergyBurned)
                let q = HKQuantity(unit: .kilocalorie(), doubleValue: kcal)
                let sample = HKCumulativeQuantitySample(type: type, quantity: q, start: start, end: end)
                builder.add([sample]) { _, _ in finish() }
            } else {
                finish()
            }
        }
    }
}
