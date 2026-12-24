import Foundation
import WatchConnectivity
import TurnikEngine

extension Notification.Name {
    /// Человек переключил настройку тренировки на этом устройстве; `object` — ключ настройки.
    static let turnikPrefChanged = Notification.Name("turnik.prefChanged")
}

/// Настройки тренировки. Действуют сразу, в том числе на идущую тренировку.
/// Телефон и часы держат одни значения: кто менял позже, того и берём.
enum WorkoutPrefs {
    static let autoPause = "autoPause", autoPauseSets = "autoPauseSets", autoRest = "autoRest"
    static let adaptive = "adaptiveTime", sideRest = "sideRestSec", nudge = "pauseNudge"
    private static let atKey = "autoPauseAt"
    private static var defaults: [String: Any] { [autoPause: true, autoPauseSets: false, autoRest: false, adaptive: true, sideRest: 0, nudge: true] }

    static func bool(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? defaults[key] as? Bool ?? false }

    /// Автопауза (после 3 минут без нажатия): в «подходах» по умолчанию выключена, в остальных форматах включена (владелец, 23.12.2026).
    static func autoPauseOn(bySets: Bool) -> Bool { bool(bySets ? autoPauseSets : autoPause) }

    /// Всё для второго устройства. Отдых между сторонами — только если его задавали.
    static var context: [String: Any] {
        let d = UserDefaults.standard
        var c: [String: Any] = ["at": d.double(forKey: atKey)]
        for k in [autoPause, autoPauseSets, autoRest, adaptive, nudge] { c[k] = bool(k) }
        if let s = d.object(forKey: sideRest) as? Int { c[sideRest] = s }
        return c
    }

    static func apply(_ c: [String: Any]) {
        let d = UserDefaults.standard
        guard let at = c["at"] as? Double else { return }
        #if os(watchOS)
        guard at >= d.double(forKey: atKey) else { return }   // при равенстве главный — телефон
        #else
        guard at > d.double(forKey: atKey) else { return }
        #endif
        for k in defaults.keys { if let v = c[k] { d.set(v, forKey: k) } }
        d.set(at, forKey: atKey)
    }

    /// Человек переключил здесь: запомнить, отдать второму устройству и сказать идущей тренировке.
    static func changed(_ key: String) {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: atKey)
        #if os(iOS)
        Link.pushLang()
        #else
        if WCSession.isSupported(), WCSession.default.activationState == .activated {
            try? WCSession.default.updateApplicationContext(["prefs": context])
        }
        #endif
        NotificationCenter.default.post(name: .turnikPrefChanged, object: key)
    }

    /// Правка журнала для настройки, влияющей на ход таймеров; у остальных настроек её нет.
    static func edit(_ key: String) -> PlanEdit? {
        switch key {
        case autoRest: .setAutoRest(bool(autoRest))
        case adaptive: .setAdaptive(bool(adaptive))
        case sideRest: (UserDefaults.standard.object(forKey: sideRest) as? Int).map { .setSideRest($0) }
        default: nil
        }
    }

    /// Пишутся в журнал на старте: тогда пересчёт тренировки не зависит от того, что переключат позже.
    static var startEdits: [PlanEdit] { [autoRest, adaptive, sideRest].compactMap(edit) }
}
