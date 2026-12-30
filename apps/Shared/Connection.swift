import Foundation
import Network
import TurnikEngine

extension Notification.Name {
    /// Связь с сервером вернулась: отправить неотправленное и обновить открытые экраны.
    static let turnikBackOnline = Notification.Name("turnik.backOnline")
}

/// Единственное место, которое знает, отвечает ли сервер. Истина — ответ сервера, а не значок Wi-Fi.
@MainActor
final class Connection: ObservableObject {
    static let shared = Connection()
    @Published private(set) var offline = false
    private var probe: Task<Void, Never>?
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { _ in
            Task { @MainActor in if Connection.shared.offline { await Connection.shared.check() } }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    /// Итог очередного запроса: код ответа или `nil`, если ответа не было.
    /// Ошибка 5xx может быть бедой одного запроса, а не сервера — тогда сначала спрашиваем сервер.
    func note(_ status: Int?) async {
        if let status, status >= 500 {
            if !offline { await check() }
        } else {
            set(offline: !serverReachable(status: status))
        }
    }

    private func set(offline now: Bool) {
        guard now != offline else { return }
        offline = now
        probe?.cancel(); probe = nil
        if now {
            probe = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(10))
                    if !Task.isCancelled { await check() }
                }
            }
        } else {
            NotificationCenter.default.post(name: .turnikBackOnline, object: nil)
        }
    }

    /// Спросить сервер прямо сейчас.
    @discardableResult
    func check() async -> Bool {
        // Не `/healthz`: он отвечает и при мёртвой базе. Спрашиваем то, что ходит в базу.
        let token = TokenStore.token
        var r = URLRequest(url: URL(string: token == nil ? "healthz" : "v1/me", relativeTo: Net.base)!.absoluteURL, cachePolicy: .reloadIgnoringLocalCacheData)
        r.timeoutInterval = 5
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let reply = try? await URLSession.shared.data(for: r)
        set(offline: !serverReachable(status: (reply?.1 as? HTTPURLResponse)?.statusCode))
        return !offline
    }
}

/// Сообщение о неудавшемся действии: без связи ничего не копится — так и говорим.
func errorText(_ error: Error) -> String { error is URLError ? tr("Нет сети — не сохранено") : error.localizedDescription }
/// То же для загрузки и запуска: системный текст «Could not connect…» приходит по-английски.
func loadText(_ error: Error) -> String { error is URLError ? tr("Нет сети") : error.localizedDescription }
