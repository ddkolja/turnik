import UIKit
import Capacitor

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Аудио-сессия поднимается на старте приложения и дальше живёт сама,
        // переживая звонки, фон и сброс медиа-служб. См. AudioSession.swift.
        AudioSessionManager.shared.setup()
        // ЗЕРКАЛЬНЫЙ СЕАНС С ЧАСОВ — СТАВИМ ПЕРВЫМ ДЕЛОМ.
        // Система зовёт обработчик сразу, как часы начали тренировку, и поднимает
        // ради этого приложение в фоне. Опоздавший обработчик = пропущенный сеанс,
        // а вместе с ним замороженная в кармане страница. См. MirroredWorkout.swift.
        MirroredWorkout.shared.install()
        // Напоминания: снять старое ежедневное и поставить по дням, пропуская день с тренировкой
        ReminderScheduler.shared.migrateIfNeeded()
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // МУЗЫКА ГАСЛА ПРИ ВХОДЕ В ПРИЛОЖЕНИЕ — вот отсюда. Здесь сессия включалась
        // при КАЖДОМ открытии, даже без тренировки, и iOS отдавала звук приложению.
        // Возврат после звонка во время тренировки обрабатывает AudioSessionManager
        // (handleForeground) — и только когда тренировка действительно идёт.

        // Дополнить напоминания на две недели вперёд
        ReminderScheduler.shared.refill()
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // Called when the app was launched with a url. Feel free to add additional processing here,
        // but if you want the App API to support tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // Called when the app was launched with an activity, including Universal Links.
        // Feel free to add additional processing here, but if you want the App API to support
        // tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

}
