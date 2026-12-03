import SwiftUI
import TurnikEngine

@main struct TurnikApp: App {
    @StateObject private var model = Model()
    var body: some Scene { WindowGroup { RootView(m: model).preferredColorScheme(.dark).tint(T.accent) } }
}

struct RootView: View {
    @ObservedObject var m: Model
    @State private var loggedIn = TokenStore.token != nil

    var body: some View {
        content.onReceive(NotificationCenter.default.publisher(for: .turnikUnauthorized)) { _ in loggedIn = false }
    }

    @ViewBuilder private var content: some View {
        if !loggedIn { LoginView { loggedIn = true } }
        else if m.state.status == .idle || m.state.status == .closed || m.state.status == .discarded { WorkoutsView(m: m) { TokenStore.token = nil; loggedIn = false } }
        else { WorkoutView(m: m, title: "iPhone") }
    }
}

struct LoginView: View {
    var onDone: () -> Void
    @State private var email = ""
    @State private var password = ""
    @State private var error = ""
    @State private var busy = false
    @State private var name = ""
    @State private var creating = false
    private func field<C: View>(_ c: () -> C) -> some View {
        c().padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(T.border, lineWidth: 1))
    }
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Text("TURNIK").font(.system(size: 40, weight: .black, design: .rounded)).tracking(3).foregroundStyle(T.accent)
            Text("Тренировки на турнике и брусьях").font(.subheadline).foregroundStyle(T.textSecondary).padding(.bottom, 12)
            if creating { field { TextField("Имя", text: $name).textInputAutocapitalization(.words).accessibilityIdentifier("login-name") } }
            field { TextField("Почта", text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled().accessibilityIdentifier("login-email") }
            field { SecureField("Пароль", text: $password).keyboardType(.asciiCapable).accessibilityIdentifier("login-password") }
            Button {
                busy = true
                Task {
                    do {
                        if creating { try await API.shared.register(displayName: name, email: email, password: password) }
                        else { try await API.shared.login(email: email, password: password) }
                        onDone()
                    }
                    catch { self.error = error.localizedDescription }
                    busy = false
                }
            } label: {
                Text(busy ? "Подождите…" : creating ? "Создать аккаунт" : "Войти").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15).background(T.accent, in: RoundedRectangle(cornerRadius: 12))
            }.disabled(busy || email.isEmpty || password.isEmpty).accessibilityIdentifier("login-button")
            Button(creating ? "Уже есть аккаунт? Войти" : "Нет аккаунта? Создать") { creating.toggle(); error = "" }
                .font(.subheadline).foregroundStyle(T.textSecondary).accessibilityIdentifier("login-mode")
            Text(error).foregroundStyle(.red).font(.caption).multilineTextAlignment(.center).accessibilityIdentifier("login-error")
            Spacer()
        }.padding(.horizontal, 24).background(T.bg.ignoresSafeArea())
    }
}

struct WorkoutsView: View {
    @ObservedObject var m: Model
    var onLogout: () -> Void
    @State private var rows: [WorkoutRow] = []
    @State private var query = ""
    @State private var error = ""
    var filtered: [WorkoutRow] { query.isEmpty ? rows : rows.filter { $0.nameRu.localizedCaseInsensitiveContains(query) } }
    var body: some View {
        NavigationStack {
            List(filtered) { w in
                Button {
                    Task {
                        do {
                            let d = try await API.shared.planData(id: w.id)
                            m.planTitle = w.nameRu
                            if m.install(planData: d, broadcast: true) { m.act(.started) } else { error = "план не разобран" }
                        } catch { self.error = error.localizedDescription }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.nameRu).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                        HStack(spacing: 10) {
                            Label("\(w.durationMinutes) мин", systemImage: "clock")
                            Label("сложность \(w.difficulty)", systemImage: "flame.fill").foregroundStyle(T.accent)
                        }.font(.caption).foregroundStyle(T.textSecondary)
                    }
                }.accessibilityIdentifier("workout-\(w.slug)")
                .listRowBackground(T.surface).listRowSeparatorTint(T.border)
            }
            .accessibilityIdentifier("workouts-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query)
            .navigationTitle("Тренировки")
            .toolbar { Button("Выйти", action: onLogout).accessibilityIdentifier("logout") }
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("error") } }
            .task { do { rows = try await API.shared.workouts() } catch { self.error = error.localizedDescription } }
        }
    }
}
