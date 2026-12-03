import SwiftUI
import AuthenticationServices

/// Вход через Telegram: страница oauth.telegram.org в системной веб-сессии, возврат через turnik2://telegram#tgAuthResult=…
/// (страницу возврата /login/telegram-app отдаёт сервер). Подпись проверяет сервер, здесь только разбор ответа.
final class TelegramLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    static func authURL(botId: String, origin: URL) -> URL {
        var c = URLComponents(string: "https://oauth.telegram.org/auth")!
        let o = "\(origin.scheme ?? "https")://\(origin.host ?? "")" + (origin.port.map { ":\($0)" } ?? "")
        c.queryItems = [.init(name: "bot_id", value: botId), .init(name: "origin", value: o), .init(name: "embed", value: "0"),
                        .init(name: "request_access", value: "write"), .init(name: "return_to", value: o + "/login/telegram-app")]
        return c.url!
    }

    /// Разобрать фрагмент возврата: #tgAuthResult=<base64url(JSON)> → поля Telegram.
    static func parse(_ url: URL) -> Data? {
        guard let frag = url.fragment, let r = frag.range(of: "tgAuthResult=") else { return nil }
        var b64 = String(frag[r.upperBound...]).removingPercentEncoding ?? ""
        if let amp = b64.firstIndex(of: "&") { b64 = String(b64[..<amp]) }
        b64 = b64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let d = Data(base64Encoded: b64), (try? JSONSerialization.jsonObject(with: d)) is [String: Any] else { return nil }
        return d
    }

    @MainActor func run(botId: String, origin: URL) async throws -> Data {
        try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: Self.authURL(botId: botId, origin: origin), callbackURLScheme: "turnik2") { url, err in
                if let url, let f = Self.parse(url) { cont.resume(returning: f) }
                else { cont.resume(throwing: err ?? APIError(status: 0, message: tr("Telegram не вернул данные входа"))) }
            }
            s.presentationContextProvider = self
            session = s
            if !s.start() { cont.resume(throwing: APIError(status: 0, message: tr("не удалось открыть Telegram"))) }
        }
    }
}

/// Кнопки «Войти через Apple / Telegram»: показываются только если сервер включил способ входа.
struct SocialButtons: View {
    @Environment(\.colorScheme) private var scheme
    var onDone: () -> Void
    var onError: (String) -> Void
    @State private var cfg = API.AuthConfig()
    @State private var telegram = TelegramLogin()

    var body: some View {
        VStack(spacing: 10) {
            if cfg.appleNative {
                SignInWithAppleButton(.signIn) { $0.requestedScopes = [.fullName, .email] } onCompletion: { result in
                    switch result {
                    case .failure(let e):
                        if (e as? ASAuthorizationError)?.code != .canceled { onError(e.localizedDescription) }
                    case .success(let auth):
                        guard let c = auth.credential as? ASAuthorizationAppleIDCredential, let d = c.identityToken, let t = String(data: d, encoding: .utf8) else { onError(tr("Apple не вернул токен")); return }
                        Task {
                            do { try await API.shared.loginApple(identityToken: t, givenName: c.fullName?.givenName, familyName: c.fullName?.familyName); onDone() }
                            catch { onError(error.localizedDescription) }
                        }
                    }
                }.signInWithAppleButtonStyle(scheme == .dark ? .white : .black).frame(height: 50).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityIdentifier("login-apple")
            }
            if !cfg.telegramBotId.isEmpty {
                Button {
                    Task { @MainActor in
                        do { let f = try await telegram.run(botId: cfg.telegramBotId, origin: API.shared.base); try await API.shared.loginTelegram(json: f); onDone() }
                        catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin { }
                        catch { onError(error.localizedDescription) }
                    }
                } label: {
                    Text(tr("Войти через Telegram")).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 15).background(Color(red: 0.16, green: 0.62, blue: 0.86), in: RoundedRectangle(cornerRadius: 12))
                }.accessibilityIdentifier("login-telegram")
            }
        }.task { cfg = await API.shared.authConfig() }
    }
}
