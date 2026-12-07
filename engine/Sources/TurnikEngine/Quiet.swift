import Foundation

// «Не беспокоить» на время тренировки. Приложение не вправе само заглушить телефон, поэтому на старте и финише
// запускает команду пользователя из «Команд», а она включает и выключает фокусирование.

public enum QuietAction: Equatable, Sendable { case on, off }

/// Что запустить сейчас. `attempted` — тренировка, для которой уже пробовали включить: повторно не дёргаем.
public func quietAction(enabled: Bool, active: Bool, workout: UUID?, attempted: UUID?, isOn: Bool) -> QuietAction? {
    if active {
        guard enabled, !isOn, let workout, workout != attempted else { return nil }
        return .on
    }
    return isOn ? .off : nil
}

/// `shortcuts://x-callback-url/run-shortcut` с возвратом в приложение.
public func shortcutURL(name: String, callback: String) -> URL? {
    var c = URLComponents()
    c.scheme = "shortcuts"; c.host = "x-callback-url"; c.path = "/run-shortcut"
    c.queryItems = [URLQueryItem(name: "name", value: name),
                    URLQueryItem(name: "x-success", value: "\(callback)://quiet/ok"),
                    URLQueryItem(name: "x-cancel", value: "\(callback)://quiet/error"),
                    URLQueryItem(name: "x-error", value: "\(callback)://quiet/error")]
    return c.url
}
