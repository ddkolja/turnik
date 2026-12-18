import Foundation
import UserNotifications

/// Пауза затянулась: пока тренировка стоит, напоминание «вернитесь» через 5 минут и дальше каждые 5 минут
/// (владелец, 17.12). Местное уведомление работает и при закрытом экране, на телефоне и на часах; снимается с возвратом к тренировке.
@MainActor
enum PauseNudge {
    private static let id = "turnik-pause-nudge"
    static let interval: TimeInterval = 300
    private static var scheduled = false

    /// Вызывается при каждом обновлении состояния: ставит напоминание на паузе и снимает вне её.
    static func update(paused: Bool) {
        guard paused != scheduled else { return }
        scheduled = paused
        let center = UNUserNotificationCenter.current()
        guard paused else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            center.removeDeliveredNotifications(withIdentifiers: [id])
            return
        }
        center.getNotificationSettings { s in
            guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
            let c = UNMutableNotificationContent()
            c.title = tr("Тренировка на паузе")
            c.body = tr("Вернитесь к тренировке: отдохнули — продолжаем.")
            c.sound = .default
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: true)))
        }
    }
}
