import SwiftUI

// Вкладки внизу: Тренировки · Упражнения · Практики · Дневник · Лента · Прогресс · Профиль.
// Практики — отдельным разделом внизу (владелец, 31.12.2026).

enum MainTab: String, CaseIterable, Identifiable {
    case workouts, exercises, practices, diary, feed, progress, profile
    var id: String { rawValue }
    var title: String {
        switch self {
        case .workouts: tr("Тренировки")
        case .exercises: tr("Упражнения")
        case .practices: tr("Практики")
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
        case .practices: "wind"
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
    @State private var showUnsent = false
    @ObservedObject private var connection = Connection.shared

    var body: some View {
        VStack(spacing: 0) {
            if connection.offline || m.unsent > 0 { offlineStrip }
            Group {
                switch tab {
                case .workouts: WorkoutsView(m: m, onLogout: onLogout)
                case .exercises: ExercisesView()
                case .practices: NavigationStack { RoutinesHubView(m: m, list: Practice.allCases.filter { $0 != .warmup && $0 != .cooldown }, title: tr("Практики")) }
                case .diary: HistoryView(m: m)
                case .feed: FeedView()
                case .progress: StatsView()
                case .profile: ProfileView(m: m, onLogout: onLogout)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            bar
        }.background(T.bg.ignoresSafeArea())
        .sheet(isPresented: $showUnsent) { UnsentView(m: m) }
        .onReceive(NotificationCenter.default.publisher(for: .turnikOpenProfile)) { _ in tab = .profile }
    }

    /// Без связи человек должен это видеть на любой вкладке; неотправленные тренировки — тоже.
    private var offlineStrip: some View {
        VStack(spacing: 2) {
            if connection.offline {
                Label(tr("Нет сети, показано сохранённое. Изменения не сохраняются"), systemImage: "wifi.slash")
            }
            if m.unsent > 0 {
                Button { showUnsent = true } label: { Label(tf("Не отправлено тренировок: %@. Посмотреть", m.unsent), systemImage: "chevron.right").frame(maxWidth: .infinity, minHeight: 32).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityIdentifier("unsent-open")
            }
        }
        .font(.footnote.weight(.semibold)).multilineTextAlignment(.center).foregroundStyle(.black)
        .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity).background(Color.orange)
        .accessibilityElement(children: .contain).accessibilityIdentifier("offline-strip")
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
                    .foregroundStyle(tab == t ? T.accentText : T.textSecondary)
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
