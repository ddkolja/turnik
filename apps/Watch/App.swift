import SwiftUI
import HealthKit
import WatchKit

/// iPhone просит часы начать тренировку (`HKHealthStore.startWatchApp`): часы поднимают сеанс HealthKit — без него пульса нет.
/// Модель общая, а не принадлежит экрану: при запуске с телефона экрана может ещё не быть.
final class WatchDelegate: NSObject, WKApplicationDelegate {
    @MainActor static let model = Model()
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Diag.log("handle(workoutConfiguration) called")
        Task { @MainActor in
            let m = Self.model
            m.startHealthIfNeeded()
            m.awaitingPhone = true
            m.link.send(.snapshot(m.session.snapshot))
        }
    }
}

@main struct TurnikWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @ObservedObject private var model = WatchDelegate.model
    // Значок этапа стоит в строке с часами (toolbar), а он рисуется только внутри NavigationStack.
    @AppStorage(AppLang.key) private var lang = ""   // язык приходит с телефона
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            WatchRoot(m: model).tint(T.accent).environment(\.locale, AppLang.locale).id(lang)
                .onChange(of: phase, initial: true) { _, p in Diag.log("watch scene \(p)") }
        }
    }
}

/// Нет тренировки — выбор тренировки (часы работают без телефона); идёт или закончена — плеер и итог.
struct WatchRoot: View {
    @ObservedObject var m: Model
    var body: some View {
        if m.awaitingPhone, m.state.status == .idle || m.state.status == .closed || m.state.status == .discarded {
            VStack(spacing: 8) {
                ProgressView()
                Text(tr("Тренировка на телефоне")).font(.system(size: 14, weight: .semibold))
                Text(tr("Получаю план…")).font(.system(size: 12)).foregroundStyle(.secondary)
            }.padding()
        } else { switch m.state.status {
        // Отдельные стеки: карточка тренировки не должна остаться поверх плеера после старта.
        case .idle, .closed, .discarded: WatchHome(m: m)
        default: NavigationStack { WorkoutView(m: m, title: tr("Часы")) }
        } }
    }
}
