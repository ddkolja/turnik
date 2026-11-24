import SwiftUI
import WatchKit
import HealthKit

@main
struct TurnikWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

/// Телефон начал тренировку — часы поднимают приложение сами.
///
/// Когда на телефоне стартует тренировка, он открывает тренировочный сеанс
/// HealthKit, и система выводит на часах наше приложение с этим сеансом.
/// Это единственный путь, которым Apple разрешает поднять программу на часах
/// с телефона; так же сделано у MapMyRide и Strava.
final class WatchDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in
            // СНАЧАЛА РАЗРЕШЕНИЕ, ПОТОМ СЕАНС.
            // Раньше разрешение HealthKit спрашивал только экран своей тренировки на часах
            // (PlayerView). Здесь, на пути «тренировку поднял телефон», его не спрашивали
            // вовсе: сеанс открывался, экран жил, а датчики молчали — ни пульса, ни калорий.
            await WorkoutSessionManager.shared.requestAuthorization()
            // Сеанс держит экран тренировки и даёт настоящие калории и пульс
            WorkoutSessionManager.shared.start()
            // Отмечаем, что сеанс — ради телефона: закроется вместе с его тренировкой
            WatchSession.shared.hkForLive = true
            // Дальше телефон каждую секунду присылает, что именно идёт сейчас,
            // и часы показывают его тренировку.
            WatchSession.shared.awaitPhoneWorkout()
        }
    }
}
