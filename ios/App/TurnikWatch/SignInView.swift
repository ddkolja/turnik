import SwiftUI
import AuthenticationServices

/// Вход прямо с часов. Телефон для этого не нужен — часы самостоятельны.
struct SignInView: View {
    @ObservedObject var link = WatchSession.shared
    @State private var busy = false
    @State private var err: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 30))
                    .foregroundStyle(T.accent)

                Text("Turnik")
                    .font(.system(size: 20, weight: .heavy))

                Text("Войди, чтобы видеть свои тренировки и прогресс")
                    .font(.system(size: 11))
                    .foregroundStyle(T.dim)
                    .multilineTextAlignment(.center)

                SignInWithAppleButton(.signIn) { req in
                    req.requestedScopes = [.fullName, .email]
                } onCompletion: { result in
                    handle(result)
                }
                .signInWithAppleButtonStyle(.white)
                .frame(height: 44)
                .disabled(busy)

                if busy { ProgressView() }
                if let err {
                    Text(err).font(.system(size: 10)).foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 6)
        }
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        guard case .success(let auth) = result,
              let cred = auth.credential as? ASAuthorizationAppleIDCredential,
              let data = cred.identityToken,
              let token = String(data: data, encoding: .utf8) else {
            err = "Не получилось войти"
            return
        }
        busy = true
        err = nil
        Task {
            let ok = await link.signInWithApple(
                identityToken: token,
                given: cred.fullName?.givenName,
                family: cred.fullName?.familyName)
            await MainActor.run {
                busy = false
                if !ok { err = "Сервер не принял вход" }
            }
        }
    }
}
