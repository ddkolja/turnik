import SwiftUI
import HealthKit
import WatchKit

extension Notification.Name { static let turnikPhoneStartedWorkout = Notification.Name("turnik.phoneStartedWorkout") }

/// iPhone просит часы начать тренировку (`HKHealthStore.startWatchApp`): часы поднимают сеанс HealthKit — без него пульса нет.
final class WatchDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        NotificationCenter.default.post(name: .turnikPhoneStartedWorkout, object: nil)
    }
}

@main struct TurnikWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @StateObject private var model = Model()
    // Значок этапа стоит в строке с часами (toolbar), а он рисуется только внутри NavigationStack.
    @AppStorage(AppLang.key) private var lang = ""   // язык приходит с телефона
    var body: some Scene {
        WindowGroup {
            WatchRoot(m: model).tint(T.accent).environment(\.locale, AppLang.locale).id(lang)
                .onReceive(NotificationCenter.default.publisher(for: .turnikPhoneStartedWorkout)) { _ in model.startHealthIfNeeded() }
        }
    }
}

/// Нет тренировки — выбор тренировки (часы работают без телефона); идёт или закончена — плеер и итог.
struct WatchRoot: View {
    @ObservedObject var m: Model
    var body: some View {
        switch m.state.status {
        // Отдельные стеки: карточка тренировки не должна остаться поверх плеера после старта.
        case .idle, .closed, .discarded: NavigationStack { WatchLibrary(m: m) }
        default: NavigationStack { WorkoutView(m: m, title: tr("Часы")) }
        }
    }
}
