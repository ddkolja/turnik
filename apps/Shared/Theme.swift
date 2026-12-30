import SwiftUI
#if os(watchOS)
import WatchKit
#else
import UIKit
#endif

/// Единый вид приложения: тёмный фон, оранжевый акцент, крупные цифры. Перенесено из старого приложения
/// (ios/App/TurnikWatch/Theme.swift и src/app/globals.css) без изменений в палитре.
/// Всё, что показывает число, набирается моноширинными цифрами — иначе счётчик «прыгает» на каждой секунде.
enum T {
    #if os(iOS)
    static let accent = Color(red: 1.00, green: 0.42, blue: 0.21)     // #ff6b35 — макет телефона (11.12.2026); часы пока прежнего оттенка
    #else
    static let accent = Color(red: 1.00, green: 0.48, blue: 0.24)
    #endif
    static let good = Color(red: 0.18, green: 0.84, blue: 0.45)
    static let warn = Color(red: 1.00, green: 0.71, blue: 0.22)
    static let cooldown = Color(red: 0.21, green: 0.77, blue: 0.94)   // #36c5f0
    static let time = Color(red: 1.00, green: 0.62, blue: 0.26)       // #ff9f43
    static let heart = Color(red: 1.00, green: 0.28, blue: 0.34)      // #ff4757
    static let label = Color(red: 0.50, green: 0.50, blue: 0.56)      // #7f7f8f
    static let track = Color(red: 0.11, green: 0.11, blue: 0.125)     // #1c1c20
    static let dim = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.30)
    static let card = Color.white.opacity(0.10)
    // Поверхности телефона: тёмная и светлая палитры из старого приложения (globals.css), переключаются темой профиля.
    #if os(iOS)
    private static func pair(_ dark: (Double, Double, Double), _ light: (Double, Double, Double)) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1) : UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1) })
    }
    static let bg = pair((0.039, 0.039, 0.059), (1, 1, 1))                         // #0a0a0f / #ffffff
    static let surface = pair((0.078, 0.078, 0.106), (0.961, 0.961, 0.969))        // #14141b / #f5f5f7
    static let surface2 = pair((0.110, 0.110, 0.149), (0.925, 0.925, 0.941))       // #1c1c26 / #ececf0 — плашки внутри карточек
    /// Зелёный и жёлтый как цвет текста: на белом прежние дают около 1.8:1.
    static let accentText = pair((1.00, 0.42, 0.21), (0.65, 0.22, 0.02))   // оранжевый текст: в светлой теме темнее, иначе не читается
    static let goodText = pair((0.18, 0.84, 0.45), (0.05, 0.47, 0.22))
    static let warnText = pair((1.00, 0.71, 0.22), (0.60, 0.36, 0.00))
    /// Текст и значки на оранжевом: белый на #ff6b35 даёт ~2.9:1, тёмный — свыше 7:1.
    static let onAccent = Color(red: 0.039, green: 0.039, blue: 0.059)
    static let border = pair((0.165, 0.165, 0.212), (0.898, 0.898, 0.918))         // #2a2a36 / #e5e5ea
    static let textSecondary = pair((0.596, 0.596, 0.651), (0.420, 0.420, 0.502))  // #9898a6 / #6b6b80
    static let text = pair((0.941, 0.941, 0.961), (0.102, 0.102, 0.180))           // #f0f0f5 / #1a1a2e
    #else
    static let bg = Color(red: 0.039, green: 0.039, blue: 0.059)
    static let surface = Color(red: 0.102, green: 0.102, blue: 0.141)
    static let surface2 = Color(red: 0.110, green: 0.110, blue: 0.149)
    static let onAccent = Color(red: 0.039, green: 0.039, blue: 0.059)
    static let border = Color(red: 0.165, green: 0.165, blue: 0.212)
    static let textSecondary = Color(red: 0.596, green: 0.596, blue: 0.651)
    static let text = Color.white
    static let accentText = accent
    #endif
}

extension Font {
    /// Заголовки, названия и крупные числа телефона: узкий жирный системный шрифт (кириллица есть), числа моноширинные.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.condensed).monospacedDigit()
    }
}

#if os(watchOS)
/// Множитель размеров: на часах числа заданы в точках для 46 мм.
let ui: CGFloat = 1
#else
/// На телефоне тот же экран крупнее — порядок и цвета те же (старое приложение так и строилось).
let ui: CGFloat = 1.7
#endif

func mmss(_ s: Int) -> String {
    let t = max(0, s)
    return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
}

/// Склонение: «1 секунда», «2 секунды», «5 секунд».
func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    let a = n % 10, b = n % 100
    if b >= 11 && b <= 14 { return many }
    return a == 1 ? one : (2...4).contains(a) ? few : many
}

enum Haptic { case click, success, start }

func haptic(_ h: Haptic) {
    #if os(watchOS)
    WKInterfaceDevice.current().play(h == .click ? .click : h == .success ? .success : .start)
    #else
    switch h {
    case .click: UIImpactFeedbackGenerator(style: .light).impactOccurred()
    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .start: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    #endif
}

struct CardBg: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(.vertical, 8 * ui).padding(.horizontal, 10 * ui)
            .background(T.card, in: RoundedRectangle(cornerRadius: 14 * ui))
    }
}
extension View { func card() -> some View { modifier(CardBg()) } }

/// Крупное число с подписью — основа экранов с метриками.
struct Metric: View {
    let value: String
    let label: String
    var color: Color = .white
    var size: CGFloat = 26
    var id = ""
    var body: some View {
        VStack(spacing: 0) {
            Text(value).font(.system(size: size * ui, weight: .heavy, design: .rounded)).monospacedDigit()
                .minimumScaleFactor(0.5).lineLimit(1).foregroundStyle(color).accessibilityIdentifier(id)
            Text(label.uppercased()).font(.system(size: 9 * ui, weight: .bold)).tracking(0.6).foregroundStyle(T.dim)
        }.frame(maxWidth: .infinity)
    }
}

/// Тема интерфейса из профиля (SYSTEM | LIGHT | DARK); идущая тренировка всегда тёмная, как в старом приложении.
enum AppTheme {
    static let key = "turnik.theme"
    static var code: String {
        get { UserDefaults.standard.string(forKey: key) ?? "SYSTEM" }
        set { if UserDefaults.standard.string(forKey: key) != newValue { UserDefaults.standard.set(newValue, forKey: key) } }
    }
    static func scheme(_ code: String) -> ColorScheme? { code == "LIGHT" ? .light : code == "DARK" ? .dark : nil }
}
