import Foundation

/// Данные тела из профиля: без них расход считался бы на «70 кг, 30 лет, мужчина».
public struct BodyProfile: Sendable, Equatable, Codable {
    public var kg: Double?
    public var age: Int?
    public var female: Bool
    /// Рост, см, и уровень из профиля (BEGINNER / INTERMEDIATE / ADVANCED): нужны для времени подхода.
    public var heightCm: Double?
    public var experience: String?

    public init(kg: Double? = nil, age: Int? = nil, female: Bool = false) {
        self.kg = kg; self.age = age; self.female = female
    }

    /// Из ответа /v1/me: дата рождения важнее записанного числом возраста.
    public init(kg: Double?, birthDate: String?, age: Int?, gender: String?, heightCm: Double? = nil, experience: String? = nil, now: Date = Date()) {
        var years = age
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        if let b = birthDate.flatMap({ f.date(from: String($0.prefix(10))) }) {
            years = Calendar(identifier: .gregorian).dateComponents([.year], from: b, to: now).year
        }
        self.init(kg: kg, age: years, female: gender?.uppercased() == "FEMALE")
        self.heightCm = heightCm; self.experience = experience
    }

    /// Темп человека для расчёта времени подхода (без выученного: его добавляет книга темпа).
    public func paceProfile(sessionsLast8Weeks: Int?) -> PaceProfile {
        var p = PaceProfile()
        switch experience?.uppercased() { case "BEGINNER": p.level = .beginner; case "ADVANCED": p.level = .advanced; default: p.level = .intermediate }
        if let kg, kg > 0, let h = heightCm, h > 0 { p.bmi = kg / ((h / 100) * (h / 100)) }
        p.sessionsLast8Weeks = sessionsLast8Weeks
        return p
    }

    /// Ккал за секунду: по пульсу, если он есть, иначе по MET шага.
    public func kcalPerSecond(heartRate: Int, step: PlanStep?, resting: Bool, extraKg: Double) -> Double {
        if heartRate > 30 { return Calories.kcalPerSecondHr(hr: heartRate, bodyKg: kg, age: age, female: female) }
        // На повторы работа считается по самим повторам (`kcalForReps`): время на упражнении — отдых.
        let met = Calories.met(phase: step?.phase ?? .main, type: step?.type ?? .reps, difficulty: nil,
                               weightKg: extraKg, bodyKg: kg, resting: resting || step?.type == .reps, paused: false,
                               name: step?.name, muscle: nil, isWeighted: step?.weighted ?? false)
        return Calories.kcalPerSecond(met: met, bodyKg: kg)
    }

    /// Ккал за сделанные повторы сверх отдыха — одно правило для всех форматов, когда пульса нет.
    public func kcalForReps(step: PlanStep, reps: Int, extraKg: Double) -> Double {
        let total = Double(max(0, reps) * step.sides)
        guard total > 0 else { return 0 }
        let weight = (kg ?? 0) > 20 ? kg : 70
        if let one = Calories.kcalPerRep(name: step.name, muscle: nil, bodyKg: weight, extraKg: extraKg) { return one * total }
        // Движение не опознано: время повторов по расчётному темпу, расход по MET сверх отдыха.
        let seconds = total * ((step.secPerRep ?? 0) > 0 ? step.secPerRep! : Timeline.secondsPerRep(difficulty: step.difficulty))
        let met = Calories.met(phase: step.phase, type: .reps, difficulty: nil, weightKg: extraKg, bodyKg: kg, resting: false,
                               paused: false, name: step.name, muscle: nil, isWeighted: step.weighted)
        return (Calories.kcalPerSecond(met: met, bodyKg: kg) - Calories.kcalPerSecond(met: Calories.baseMet, bodyKg: kg)) * seconds
    }
}

/// Расход за повторы, когда пульса нет. Держится за записи: исправили или удалили подход — калории меняются вместе с ним.
public struct RepEnergy: Codable, Sendable, Equatable {
    /// Ккал за повтор по каждой записи; 0 — подход уже посчитан по пульсу.
    private var perRep: [String: Double] = [:]
    public init() {}
    public mutating func update(_ results: [StepResult], byPulse: Bool, cost: (StepResult) -> Double) -> Double {
        results.reduce(0) { sum, r in
            guard !r.skipped, r.reps > 0 else { return sum }
            let key = "\(r.id)@\(r.endedAt)"
            let one = perRep[key] ?? (byPulse ? 0 : cost(r))
            perRep[key] = one
            return sum + one * Double(r.reps)
        }
    }
}
