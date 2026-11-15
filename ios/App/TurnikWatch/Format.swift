import SwiftUI

/// Русские окончания: «5 кругов», а не «5 круга».
func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let n10 = n % 10, n100 = n % 100
    if n10 == 1 && n100 != 11 { return one }
    if (2...4).contains(n10) && !(12...14).contains(n100) { return few }
    return many
}

/// Цвет формата — тот же, что на карточках в приложении на телефоне.
func formatColor(_ f: String) -> Color {
    switch f {
    case "CIRCUIT": return Color(red: 0.30, green: 0.67, blue: 0.97)
    case "SETS_REPS": return Color(red: 0.53, green: 0.56, blue: 0.60)
    case "FOR_TIME": return Color(red: 1.00, green: 0.30, blue: 0.44)
    case "AMRAP": return Color(red: 0.65, green: 0.37, blue: 0.92)
    case "EMOM": return Color(red: 0.18, green: 0.84, blue: 0.45)
    case "TABATA": return Color(red: 1.00, green: 0.72, blue: 0.00)
    case "MAX_REPS": return Color(red: 1.00, green: 0.48, blue: 0.24)
    default: return .orange
    }
}

func formatName(_ f: String) -> String {
    switch f {
    case "CIRCUIT": return "Круговая"
    case "SETS_REPS": return "Подходы"
    case "FOR_TIME": return "На время"
    case "AMRAP": return "AMRAP"
    case "EMOM": return "EMOM"
    case "TABATA": return "Табата"
    case "MAX_REPS": return "На максимум"
    default: return ""
    }
}

/// Схематичный значок тренировки — как «бег» или «плавание» у Apple.
/// Берём по основной группе мышц: с одного взгляда видно, о чём тренировка.
func workoutIcon(_ muscle: String, place: String) -> String {
    switch muscle {
    case "BACK": return "figure.play"
    case "CHEST": return "figure.strengthtraining.traditional"
    case "ARMS": return "dumbbell"
    case "SHOULDERS": return "figure.arms.open"
    case "LEGS": return "figure.stair.stepper"
    case "CORE": return "figure.core.training"
    case "CARDIO_GROUP": return "figure.run"
    default: return place == "HOME" ? "house" : "figure.strengthtraining.functional"
    }
}
