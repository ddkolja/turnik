import SwiftUI

/// Единый вид приложения на часах: тёмный фон, оранжевый акцент, крупные цифры.
/// Всё, что показывает число, набирается моноширинными цифрами — иначе счётчик
/// «прыгает» на каждой смене секунды.
enum T {
    static let accent = Color(red: 1.00, green: 0.48, blue: 0.24)
    static let good = Color(red: 0.18, green: 0.84, blue: 0.45)
    static let warn = Color(red: 1.00, green: 0.71, blue: 0.22)
    static let dim = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.30)
    static let card = Color.white.opacity(0.10)
}

/// Крупное число с подписью — основа всех экранов с метриками.
struct Metric: View {
    let value: String
    let label: String
    var color: Color = .white
    var size: CGFloat = 26

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .foregroundStyle(color)
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(T.dim)
        }
        .frame(maxWidth: .infinity)
    }
}

struct CardBg: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(T.card, in: RoundedRectangle(cornerRadius: 14))
    }
}

extension View {
    func card() -> some View { modifier(CardBg()) }
}

func mmss(_ s: Int) -> String {
    String(format: "%d:%02d", s / 60, s % 60)
}

func hmm(_ mins: Int) -> String {
    mins >= 60 ? "\(mins / 60)ч \(mins % 60)м" : "\(mins)м"
}

/// Часов без пропуска: честно объясняем, почему пусто, и даём кнопку повтора.
/// Пропуск приходит с телефона — на часах никакого входа не требуется.
struct NeedPhoneView: View {
    @ObservedObject var link = WatchSession.shared
    @State private var asking = false

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "iphone.and.arrow.forward")
                .font(.system(size: 20)).foregroundStyle(T.accent)
            Text("Нет доступа к твоим данным")
                .font(.system(size: 12, weight: .bold))
                .multilineTextAlignment(.center)
            Text("Открой Turnik на телефоне один раз — часы возьмут доступ сами.")
                .font(.system(size: 10)).foregroundStyle(T.dim)
                .multilineTextAlignment(.center)
            Button {
                asking = true
                link.askPhoneForToken()
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { asking = false }
            } label: {
                if asking { ProgressView() } else { Text("Спросить телефон").font(.system(size: 12, weight: .bold)) }
            }
            .tint(T.accent)
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 6)
    }
}
