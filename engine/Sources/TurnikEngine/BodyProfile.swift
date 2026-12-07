import Foundation

/// Данные тела из профиля: без них расход считался бы на «70 кг, 30 лет, мужчина».
public struct BodyProfile: Sendable, Equatable, Codable {
    public var kg: Double?
    public var age: Int?
    public var female: Bool

    public init(kg: Double? = nil, age: Int? = nil, female: Bool = false) {
        self.kg = kg; self.age = age; self.female = female
    }

    /// Из ответа /v1/me: дата рождения важнее записанного числом возраста.
    public init(kg: Double?, birthDate: String?, age: Int?, gender: String?, now: Date = Date()) {
        var years = age
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        if let b = birthDate.flatMap({ f.date(from: String($0.prefix(10))) }) {
            years = Calendar(identifier: .gregorian).dateComponents([.year], from: b, to: now).year
        }
        self.init(kg: kg, age: years, female: gender?.uppercased() == "FEMALE")
    }

    /// Ккал за секунду: по пульсу, если он есть, иначе по MET шага.
    public func kcalPerSecond(heartRate: Int, step: PlanStep?, resting: Bool, extraKg: Double) -> Double {
        if heartRate > 30 { return Calories.kcalPerSecondHr(hr: heartRate, bodyKg: kg, age: age, female: female) }
        let met = Calories.met(phase: step?.phase ?? .main, type: step?.type ?? .reps, difficulty: nil,
                               weightKg: extraKg, bodyKg: kg, resting: resting, paused: false,
                               name: step?.name, muscle: nil, isWeighted: step?.weighted ?? false)
        return Calories.kcalPerSecond(met: met, bodyKg: kg)
    }
}
