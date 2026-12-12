import SwiftUI

// Структура приложения — как в старом: шесть вкладок внизу (BottomNav):
// Тренировки · Упражнения · Дневник · Лента · Прогресс · Профиль.

enum MainTab: String, CaseIterable, Identifiable {
    case workouts, exercises, diary, feed, progress, profile
    var id: String { rawValue }
    var title: String {
        switch self {
        case .workouts: tr("Тренировки")
        case .exercises: tr("Упражнения")
        case .diary: tr("Дневник")
        case .feed: tr("Лента")
        case .progress: tr("Прогресс")
        case .profile: tr("Профиль")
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

extension Notification.Name { static let turnikOpenProfile = Notification.Name("turnik.openProfile") }

struct MainTabs: View {
    @ObservedObject var m: Model
    var onLogout: () -> Void
    @State private var tab: MainTab = .workouts
    @ObservedObject private var connection = Connection.shared

    var body: some View {
        VStack(spacing: 0) {
            if connection.offline || m.unsent > 0 { offlineStrip }
            Group {
                switch tab {
                case .workouts: WorkoutsView(m: m, onLogout: onLogout)
                case .exercises: ExercisesView()
                case .diary: HistoryView(m: m)
                case .feed: FeedView()
                case .progress: StatsView()
                case .profile: ProfileView(onLogout: onLogout)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            bar
        }.background(T.bg.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: .turnikOpenProfile)) { _ in tab = .profile }
    }

    /// Без связи человек должен это видеть на любой вкладке; неотправленные тренировки — тоже.
    private var offlineStrip: some View {
        VStack(spacing: 2) {
            if connection.offline {
                Label(tr("Нет сети, показано сохранённое. Изменения не сохраняются"), systemImage: "wifi.slash")
            }
            if m.unsent > 0 { Text(tf("Не отправлено тренировок: %@", m.unsent)) }
        }
        .font(.footnote.weight(.semibold)).multilineTextAlignment(.center).foregroundStyle(.black)
        .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity).background(Color.orange)
        .accessibilityElement(children: .combine).accessibilityIdentifier("offline-strip")
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { t in
                Button { tab = t } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.icon).font(.system(size: 22, weight: .semibold)).frame(height: 24)
                        Text(t.title).font(.system(size: 9.5, weight: .semibold)).tracking(-0.2).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .foregroundStyle(tab == t ? T.accent : T.textSecondary)
                    .overlay(alignment: .top) { if tab == t { Rectangle().fill(T.accent).frame(height: 3) } }   // планка-турник над активной вкладкой
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(t.title).accessibilityIdentifier("tab-\(t.rawValue)")
                    .accessibilityAddTraits(tab == t ? [.isButton, .isSelected] : .isButton)
            }
        }
        .background(T.surface.ignoresSafeArea(edges: .bottom))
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
