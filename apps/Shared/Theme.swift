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
    static let accent = Color(red: 1.00, green: 0.48, blue: 0.24)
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
    // Поверхности телефона (--bg-primary, --bg-card, --border-color, --text-secondary тёмной темы)
    static let bg = Color(red: 0.039, green: 0.039, blue: 0.059)      // #0a0a0f
    static let surface = Color(red: 0.102, green: 0.102, blue: 0.141) // #1a1a24
    static let border = Color(red: 0.165, green: 0.165, blue: 0.212)  // #2a2a36
    static let textSecondary = Color(red: 0.596, green: 0.596, blue: 0.651) // #9898a6
}

#if os(watchOS)
/// Множитель размеров: на часах числа заданы в точках для 46 мм.
let ui: CGFloat = 1
#else
/// На телефоне тот же экран крупнее — порядок и цвета те же (старое приложение так и строилось).
let ui: CGFloat = 1.7
#endif

func mmss(_ s: Int) -> String { String(format: "%d:%02d", max(0, s) / 60, max(0, s) % 60) }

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
