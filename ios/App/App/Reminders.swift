import Foundation
import UIKit
import Capacitor
import UserNotifications

/// Напоминание о тренировке.
///
/// РАНЬШЕ стояло одно повторяющееся уведомление на 19:00 — оно приходило каждый день,
/// даже если человек уже отзанимался. Повторяющееся уведомление нельзя пропустить на один день.
/// ТЕПЕРЬ это отдельные уведомления на ближайшие 14 дней. Тренировка закончилась —
/// сегодняшнее снимается. Список дополняется при каждом открытии приложения.
final class ReminderScheduler {
    static let shared = ReminderScheduler()

    private let center = UNUserNotificationCenter.current()
    private let d = UserDefaults.standard
    private let oldRepeatingId = "turnik-daily-reminder"
    private let prefix = "turnik-day-"
    private let daysAhead = 14

    private var enabled: Bool { d.bool(forKey: "reminder.enabled") }
    private var hour: Int { d.object(forKey: "reminder.hour") as? Int ?? 19 }
    private var minute: Int { d.object(forKey: "reminder.minute") as? Int ?? 0 }
    private var title: String { d.string(forKey: "reminder.title") ?? "Время тренировки" }
    private var body: String { d.string(forKey: "reminder.body") ?? "Турник ждёт. Даже 15 минут сохранят серию." }

    private static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private func dayKey(_ date: Date) -> String { Self.dayFmt.string(from: date) }

    func enable(hour: Int, minute: Int, title: String?, body: String?) {
        d.set(true, forKey: "reminder.enabled")
        d.set(hour, forKey: "reminder.hour")
        d.set(minute, forKey: "reminder.minute")
        if let title { d.set(title, forKey: "reminder.title") }
        if let body { d.set(body, forKey: "reminder.body") }
        refill()
    }

    func disable() {
        d.set(false, forKey: "reminder.enabled")
        removeAll()
    }

    /// Сегодня тренировка была — сегодня не напоминаем.
    /// Заодно запоминаем день: напоминание придёт не раньше, чем после ДВУХ
    /// пропущенных дней подряд. Один день отдыха — это часть плана, а не прогул.
    func trainedToday() {
        d.set(dayKey(Date()), forKey: "reminder.trainedDay")
        center.removePendingNotificationRequests(withIdentifiers: [prefix + dayKey(Date())])
        center.removeDeliveredNotifications(withIdentifiers: [prefix + dayKey(Date())])
        refill()
    }

    /// Поставить уведомления на ближайшие дни, кроме дня, когда уже тренировался.
    func refill(completion: (() -> Void)? = nil) {
        // Старое повторяющееся уведомление снимаем в любом случае — именно оно приходило после тренировки
        center.removePendingNotificationRequests(withIdentifiers: [oldRepeatingId])
        guard enabled else { completion?(); return }
        let trainedDay = d.string(forKey: "reminder.trainedDay")
        let cal = Calendar.current
        let now = Date()
        center.getPendingNotificationRequests { pending in
            let have = Set(pending.map { $0.identifier }.filter { $0.hasPrefix(self.prefix) })
            var wanted = Set<String>()
            let group = DispatchGroup()
            // День последней тренировки: от него считаем, сколько дней человек отдыхает
            let lastTrained: Date? = trainedDay.flatMap { Self.dayFmt.date(from: $0) }
            for offset in 0..<self.daysAhead {
                guard let day = cal.date(byAdding: .day, value: offset, to: now) else { continue }
                let key = self.dayKey(day)
                if key == trainedDay { continue }
                // НЕ ДЁРГАЕМ ПОСЛЕ ОДНОГО ДНЯ ОТДЫХА. «Позанимайся» имеет смысл,
                // когда не тренировался два дня подряд, а не на следующий же день
                // после тренировки: шесть занятий в неделю — это полная неделя.
                if let last = lastTrained,
                   let gap = cal.dateComponents([.day], from: cal.startOfDay(for: last), to: cal.startOfDay(for: day)).day,
                   gap < 2 { continue }
                var comps = cal.dateComponents([.year, .month, .day], from: day)
                comps.hour = self.hour
                comps.minute = self.minute
                guard let fire = cal.date(from: comps), fire > now else { continue }
                let id = self.prefix + key
                wanted.insert(id)
                if have.contains(id) { continue }
                let content = UNMutableNotificationContent()
                content.title = self.title
                content.body = self.body
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                group.enter()
                self.center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in group.leave() }
            }
            // Лишние (сменилось время, день с тренировкой) — убрать
            let stale = have.subtracting(wanted)
            if !stale.isEmpty { self.center.removePendingNotificationRequests(withIdentifiers: Array(stale)) }
            group.notify(queue: .main) { completion?() }
        }
    }

    // MARK: - Подсказки на экран очков и часов
    //
    // УПРАЖНЕНИЕ ПЕРЕД ГЛАЗАМИ. Умные очки и часы показывают уведомления с телефона.
    // Если включить это в настройках плеера, на каждый шаг тренировки приходит короткое
    // уведомление — «Отжимания · 30 раз», «Отдых · 60 секунд». Поднял глаза, увидел,
    // что делать, и не лезешь в карман за телефоном. Тренировка кончилась — всё снимается.

    private let stepPrefix = "turnik-step-"

    /// Поставить подсказки на шаги. Список полностью заменяет прежний.
    func scheduleSteps(_ items: [(at: Double, title: String, body: String)]) {
        clearSteps()
        let now = Date().timeIntervalSince1970
        for (i, it) in items.enumerated() {
            let delay = it.at / 1000 - now
            guard delay > 0.5, delay < 6 * 3600 else { continue }   // дальше шести часов не загадываем
            let c = UNMutableNotificationContent()
            c.title = it.title
            c.body = it.body
            c.sound = nil                                           // звук ведёт сам плеер
            c.interruptionLevel = .timeSensitive                    // чтобы дошло на очки и часы сразу
            let t = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            center.add(UNNotificationRequest(identifier: stepPrefix + String(i), content: c, trigger: t))
        }
    }

    /// Тренировка кончилась или её бросили — подсказок больше нет.
    func clearSteps() {
        center.getPendingNotificationRequests { reqs in
            let ids = reqs.map { $0.identifier }.filter { $0.hasPrefix(self.stepPrefix) }
            if !ids.isEmpty { self.center.removePendingNotificationRequests(withIdentifiers: ids) }
        }
        center.getDeliveredNotifications { notes in
            let ids = notes.map { $0.request.identifier }.filter { $0.hasPrefix(self.stepPrefix) }
            if !ids.isEmpty { self.center.removeDeliveredNotifications(withIdentifiers: ids) }
        }
    }

    /// Время поменялось — уведомления с прежним временем снимаем и ставим заново.
    func rescheduleAll(completion: (() -> Void)? = nil) {
        center.getPendingNotificationRequests { pending in
            let ids = pending.map { $0.identifier }.filter { $0.hasPrefix(self.prefix) }
            self.center.removePendingNotificationRequests(withIdentifiers: ids)
            self.refill(completion: completion)
        }
    }

    private func removeAll() {
        center.getPendingNotificationRequests { pending in
            let ids = pending.map { $0.identifier }.filter { $0.hasPrefix(self.prefix) || $0 == self.oldRepeatingId }
            self.center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    /// Прежние сборки ставили повторяющееся уведомление. Если оно есть — человек напоминания включал:
    /// переводим на новую схему при первом запуске новой сборки.
    func migrateIfNeeded() {
        guard d.object(forKey: "reminder.enabled") == nil else { refill(); return }
        center.getPendingNotificationRequests { pending in
            if pending.contains(where: { $0.identifier == self.oldRepeatingId }) {
                self.d.set(true, forKey: "reminder.enabled")
            }
            self.refill()
        }
    }
}

@objc(RemindersPlugin)
public class RemindersPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "RemindersPlugin"
    public let jsName = "Reminders"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "request", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scheduleDaily", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cancelDaily", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "trainedToday", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scheduleSteps", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "clearSteps", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "quiet", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "openSettings", returnType: CAPPluginReturnPromise),
    ]

    private let center = UNUserNotificationCenter.current()

    /// granted / denied / notDetermined — чтобы показать честное состояние в профиле
    /// НЕ БЕСПОКОИТЬ ВО ВРЕМЯ ТРЕНИРОВКИ.
    ///
    /// Снимаем ВСЕ наши уже назначенные уведомления, пока идёт занятие, и ставим их
    /// обратно после. Чужие уведомления — звонки, мессенджеры — приложение в iOS
    /// отключить не может: это умеет только «Фокус» самого телефона. Врать об этом
    /// нельзя, поэтому рядом с кнопкой стоит переход в настройки.
    @objc func quiet(_ call: CAPPluginCall) {
        let on = call.getBool("on") ?? true
        let center = UNUserNotificationCenter.current()
        if on {
            center.removeAllPendingNotificationRequests()
            call.resolve(["ok": true])
        } else {
            // Тренировка кончилась — возвращаем обычное расписание
            ReminderScheduler.shared.migrateIfNeeded()
            call.resolve(["ok": true])
        }
    }

    /// Открыть настройки приложения: оттуда человек доходит до «Фокуса»
    @objc func openSettings(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
        call.resolve(["ok": true])
    }

    @objc func status(_ call: CAPPluginCall) {
        center.getNotificationSettings { s in
            let v: String
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: v = "granted"
            case .denied: v = "denied"
            default: v = "default"
            }
            call.resolve(["status": v])
        }
    }

    /// Спросить разрешение. Система показывает окно только один раз; дальше — из настроек iOS.
    @objc func request(_ call: CAPPluginCall) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { ok, err in
            call.resolve(["granted": ok, "error": err?.localizedDescription ?? ""])
        }
    }

    /// Напоминание в заданное время (по умолчанию 19:00) — в дни без тренировки.
    @objc func scheduleDaily(_ call: CAPPluginCall) {
        let hour = call.getInt("hour") ?? 19
        let minute = call.getInt("minute") ?? 0
        let S = ReminderScheduler.shared
        S.enable(hour: hour, minute: minute, title: call.getString("title"), body: call.getString("body"))
        S.rescheduleAll { call.resolve(["scheduled": true, "hour": hour, "minute": minute]) }
    }

    @objc func cancelDaily(_ call: CAPPluginCall) {
        ReminderScheduler.shared.disable()
        call.resolve(["cancelled": true])
    }

    /// Тренировка закончена — сегодня напоминание не приходит.
    /// Подсказки на экран очков и часов: что делать на каждом шаге тренировки.
    @objc func scheduleSteps(_ call: CAPPluginCall) {
        var items: [(at: Double, title: String, body: String)] = []
        for o in call.getArray("steps", JSObject.self) ?? [] {
            let at: Double? = (o["at"] as? NSNumber)?.doubleValue ?? (o["at"] as? Double)
            guard let at, let title = o["title"] as? String else { continue }
            items.append((at: at, title: title, body: o["body"] as? String ?? ""))
        }
        ReminderScheduler.shared.scheduleSteps(items)
        call.resolve(["ok": true, "count": items.count])
    }

    @objc func clearSteps(_ call: CAPPluginCall) {
        ReminderScheduler.shared.clearSteps()
        call.resolve(["ok": true])
    }

    @objc func trainedToday(_ call: CAPPluginCall) {
        ReminderScheduler.shared.trainedToday()
        call.resolve(["ok": true])
    }
}
