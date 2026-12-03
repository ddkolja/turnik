import SwiftUI

// Структура приложения — как в старом: шесть вкладок внизу (BottomNav):
// Тренировки · Упражнения · Дневник · Лента · Прогресс · Профиль.

enum MainTab: String, CaseIterable, Identifiable {
    case workouts, exercises, diary, feed, progress, profile
    var id: String { rawValue }
    var title: String {
        switch self {
        case .workouts: "Тренировки"
        case .exercises: "Упражнения"
        case .diary: "Дневник"
        case .feed: "Лента"
        case .progress: "Прогресс"
        case .profile: "Профиль"
        }
    }
    var icon: String {
        switch self {
        case .workouts: "dumbbell"
        case .exercises: "square.grid.2x2"
        case .diary: "checkmark"
        case .feed: "bubble.left"
        case .progress: "waveform.path.ecg"
        case .profile: "person"
        }
    }
}

struct MainTabs: View {
    @ObservedObject var m: Model
    var onLogout: () -> Void
    @State private var tab: MainTab = .workouts

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .workouts: WorkoutsView(m: m, onLogout: onLogout)
                case .exercises: ExercisesView()
                case .diary: HistoryView()
                case .feed: ComingSoonView(icon: "bubble.left", title: "Лента", text: "Лента сообщества переносится из старого приложения.")
                case .progress: StatsView()
                case .profile: ProfileView(onLogout: onLogout)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            bar
        }.background(T.bg.ignoresSafeArea())
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { t in
                Button { tab = t } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 20, weight: .semibold))
                        Text(t.title).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .foregroundStyle(tab == t ? T.accent : T.textSecondary)
                }.buttonStyle(.plain).accessibilityLabel(t.title).accessibilityIdentifier("tab-\(t.rawValue)")
                    .accessibilityAddTraits(tab == t ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, 4).background(T.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(T.border).frame(height: 1) }
    }
}

struct ComingSoonView: View {
    let icon: String, title: String, text: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(T.accent)
            Text(title).font(.system(size: 24, weight: .heavy))
            Text(text).font(.subheadline).foregroundStyle(T.textSecondary).multilineTextAlignment(.center).frame(maxWidth: 320)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(T.bg)
    }
}

/// Заглушка до переноса каталога упражнений (следующий шаг).
struct ExercisesView: View {
    var body: some View { ComingSoonView(icon: "square.grid.2x2", title: "Упражнения", text: "Каталог упражнений переносится из старого приложения.") }
}
