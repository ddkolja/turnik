import SwiftUI
import TurnikEngine

@main struct TurnikApp: App {
    @StateObject private var model = Model()
    var body: some Scene { WindowGroup { RootView(m: model) } }
}

struct RootView: View {
    @ObservedObject var m: Model
    @State private var loggedIn = TokenStore.token != nil

    var body: some View {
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
    var body: some View {
        VStack(spacing: 12) {
            Text("Turnik").font(.largeTitle)
            TextField("Почта", text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled()
                .textFieldStyle(.roundedBorder).accessibilityIdentifier("login-email")
            SecureField("Пароль", text: $password).keyboardType(.asciiCapable).textFieldStyle(.roundedBorder).accessibilityIdentifier("login-password")
            Button("Войти") {
                Task {
                    do { try await API.shared.login(email: email, password: password); onDone() }
                    catch { self.error = error.localizedDescription }
                }
            }.buttonStyle(.borderedProminent).accessibilityIdentifier("login-button")
            Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("login-error")
        }.padding()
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
                    VStack(alignment: .leading) { Text(w.nameRu); Text("\(w.durationMinutes) мин · сложность \(w.difficulty)").font(.caption).foregroundStyle(.secondary) }
                }.accessibilityIdentifier("workout-\(w.slug)")
            }
            .accessibilityIdentifier("workouts-list")
            .searchable(text: $query)
            .navigationTitle("Тренировки")
            .toolbar { Button("Выйти", action: onLogout).accessibilityIdentifier("logout") }
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("error") } }
            .task { do { rows = try await API.shared.workouts() } catch { self.error = error.localizedDescription } }
        }
    }
}
