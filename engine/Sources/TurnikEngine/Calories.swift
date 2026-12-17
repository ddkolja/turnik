import Foundation

/// Расход калорий — точный перенос `turnik-archive/src/lib/calories.ts`.
///
/// Считаем по фактическому времени, секунда за секундой, двумя способами:
///  1. есть пульс — формула Keytel (2005), как в спортивных часах;
///  2. пульса нет — по MET из «Компендиума физической активности» Айнсворта (2011).
/// Плюс цена одного повтора по механике (работа = масса × g × высота, КПД мышц 22%).
public enum Calories {
    /// Расход покоя, на который ложится работа (компендиум 07021 — стоя спокойно 1.5, в тренировке 2.0).
    public static let baseMet: Double = 2.0

    /// MET конкретного движения (компендиум Айнсворта). nil — движение не опознано.
    public static func metForMove(name: String?, type: PlanStep.StepType?, muscle: String?, weighted: Bool, difficulty: Int?) -> Double? {
        let n = (name ?? "").lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }

        if has("бег в гору", " в гору") { return 12.0 }
        if has("спринт") { return 11.0 }
        if has("бег", "пробеж", "jog", "run") { return 9.8 }
        if has("скакалк") { return 11.8 }
        if has("бёрпи", "бурпи", "берпи") { return 8.0 }
        if has("прыж") { return 8.0 }

        if has("растяж", "стретч", "шпагат") { return 2.3 }
        if has("дыхан", "вдох", "выдох", "бодифлекс") { return 1.8 }
        if has("распев", "вокал", "гамма", "стаккато", "легато") { return 1.8 }

        if type == .time && has("планк", "вис", "уголок", "стойка", "удержан", "полка") { return 3.8 }

        if weighted { return (difficulty ?? 2) >= 3 ? 6.0 : 3.5 }

        if has("подтягиван", "выход силой", "отжиман", "брусь", "планш", "флаг", "горизонт") { return 8.0 }
        if has("присед", "выпад", "пистолет", "ягодич", "икр", "носк") { return 5.0 }
        if muscle == "CORE" || has("пресс", "скручиван", "планк") { return 5.0 }
        if muscle == "CARDIO_GROUP" { return 7.0 }
        return nil
    }

    /// MET текущего момента: пауза, отдых, движение, разминка/заминка или сложность.
    public static func met(phase: PlanStep.Phase, type: PlanStep.StepType, difficulty: Int?, weightKg: Double,
                           bodyKg: Double?, resting: Bool, paused: Bool,
                           name: String?, muscle: String?, isWeighted: Bool) -> Double {
        if paused { return 1.2 }
        if resting { return 2.0 }   // между подходами человек стоит и дышит, но тренировка идёт
        let body = (bodyKg ?? 70) > 20 ? (bodyKg ?? 70) : 70
        let extra = max(0, weightKg)
        if let exact = metForMove(name: name, type: type, muscle: muscle, weighted: extra > 0 || isWeighted, difficulty: difficulty) {
            var m = exact
            if extra > 0 { m *= 1 + min(0.6, (extra / body) * 0.4) }
            let d = min(5, max(1, difficulty ?? 3))
            m *= 1 + Double(d - 3) * 0.05
            return m
        }
        if phase == .warmup { return 4.0 }
        if phase == .cooldown { return 2.5 }
        let d = min(5, max(1, difficulty ?? 2))
        var m = type == .time ? 4.0 + Double(d) * 0.6 : 5.0 + Double(d) * 0.8
        if extra > 0 { m *= 1 + min(0.6, (extra / body) * 0.4) }
        return m
    }

    /// Ккал за секунду по MET.
    public static func kcalPerSecond(met: Double, bodyKg: Double?) -> Double {
        let w = (bodyKg ?? 70) > 20 ? (bodyKg ?? 70) : 70
        return (met * w * 0.0175) / 60
    }

    /// Ккал в минуту по пульсу — формула Keytel (2005). Без данных: 30 лет, мужчина.
    public static func kcalPerMinute(hr: Int, bodyKg: Double?, age: Int?, female: Bool) -> Double {
        let w = (bodyKg ?? 70) > 20 ? (bodyKg ?? 70) : 70
        let a = (age ?? 30) > 5 && (age ?? 30) < 100 ? (age ?? 30) : 30
        let h = Double(hr)
        let kJ = female
            ? -20.4022 + 0.4472 * h - 0.1263 * w + 0.074 * Double(a)
            : -55.0969 + 0.6309 * h + 0.1988 * w + 0.2017 * Double(a)
        return max(0.6, kJ / 4.184)
    }

    /// Ккал за секунду по пульсу.
    public static func kcalPerSecondHr(hr: Int, bodyKg: Double?, age: Int?, female: Bool) -> Double {
        kcalPerMinute(hr: hr, bodyKg: bodyKg, age: age, female: female) / 60
    }

    /// Цена одного повтора по механике движения: доля веса тела, амплитуда, КПД мышц.
    public static func kcalPerRep(name: String?, muscle: String?, bodyKg: Double?, extraKg: Double) -> Double? {
        let n = (name ?? "").lowercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        var share: Double = 0, rom: Double = 0
        if has("подтягиван", "выход силой", "подтяг") { share = 0.90; rom = 0.55 }
        else if has("брусь", "отжимания на брусь") { share = 0.90; rom = 0.50 }
        else if has("отжиман") { share = 0.65; rom = 0.45 }
        else if has("присед", "пистолет") { share = 0.85; rom = 0.50 }
        else if has("выпад") { share = 0.85; rom = 0.45 }
        else if has("подъём на носки", "носк") { share = 0.90; rom = 0.12 }
        else if has("пресс", "скручиван", "подъём ног", "уголок") { share = 0.40; rom = 0.35 }
        else if has("берпи", "бёрпи", "бурпи") { share = 0.80; rom = 0.60 }
        else if has("прыж") { share = 1.00; rom = 0.30 }
        else if has("тяга", "жим", "разведен", "сгибан", "разгибан", "подъём на бицепс") { share = 0.0; rom = 0.45 }
        else if muscle == "LEGS" { share = 0.80; rom = 0.45 }
        else if ["CHEST", "BACK", "ARMS", "SHOULDERS"].contains(muscle ?? "") { share = 0.55; rom = 0.45 }
        else { return nil }
        let body = (bodyKg ?? 0) > 20 ? (bodyKg ?? 0) : 0
        guard body > 0 else { return nil }
        let moved = body * share + max(0, extraKg)
        guard moved > 0 else { return nil }
        let joules = moved * 9.81 * rom
        // КПД 0.22: механическая эффективность 22–26% (PubMed 8923647), данные по изолированной четырёхглавой мышце
        let metabolic = joules / 0.22
        return metabolic / 4184
    }
}
