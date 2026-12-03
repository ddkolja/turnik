import SwiftUI
import AuthenticationServices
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
        else if m.state.status == .idle || m.state.status == .closed || m.state.status == .discarded {
            MainTabs(m: m) { TokenStore.token = nil; loggedIn = false }
        }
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
            SocialButtons(onDone: onDone, onError: { error = $0 })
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
    @State private var onlyMine = false
    @State private var onlyFav = false
    @State private var favs: Set<String> = []
    @State private var level = 0                    // 0 — любая сложность
    @State private var editing: EditTarget?
    @State private var removing: WorkoutRow?

    private struct EditTarget: Identifiable { let id: String?; var key: String { id ?? "new" } }

    var filtered: [WorkoutRow] {
        rows.filter { (!onlyMine || $0.own) && (!onlyFav || favs.contains($0.id)) && (level == 0 || $0.difficulty == level)
            && (query.isEmpty || $0.nameRu.localizedCaseInsensitiveContains(query)) }
    }

    private func reload() async {
        do { rows = try await API.shared.workouts(); error = "" } catch { self.error = error.localizedDescription }
        favs = Set((try? await API.shared.favoriteIDs("workouts")) ?? [])
    }

    private func toggleFav(_ id: String) {
        let was = favs.contains(id)
        if was { favs.remove(id) } else { favs.insert(id) }
        Task {
            do { if try await API.shared.toggleFavorite("workouts", id: id) { favs.insert(id) } else { favs.remove(id) } }
            catch { if was { favs.insert(id) } else { favs.remove(id) }; self.error = error.localizedDescription }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                filters.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                ForEach(filtered) { w in
                    HStack(spacing: 8) {
                    Button { start(w) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(w.nameRu).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                                if w.own { Text("моя").font(.system(size: 10, weight: .heavy)).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(T.accent.opacity(0.18), in: Capsule()).foregroundStyle(T.accent) }
                            }
                            HStack(spacing: 10) {
                                Label("\(w.durationMinutes) мин", systemImage: "clock")
                                Label("сложность \(w.difficulty)", systemImage: "flame.fill").foregroundStyle(T.accent)
                            }.font(.caption).foregroundStyle(T.textSecondary)
                        }
                    }.accessibilityIdentifier("workout-\(w.slug)")
                    Spacer(minLength: 0)
                    Button { toggleFav(w.id) } label: {
                        Image(systemName: favs.contains(w.id) ? "heart.fill" : "heart").font(.system(size: 19))
                            .foregroundStyle(favs.contains(w.id) ? Color(red: 1, green: 0.30, blue: 0.43) : T.textSecondary).frame(width: 40, height: 40)
                    }.buttonStyle(.plain).accessibilityLabel("В избранное").accessibilityIdentifier("wfav-\(w.slug)")
                    }
                    .contextMenu {
                        if w.own {
                            Button { editing = EditTarget(id: w.id) } label: { Label("Изменить", systemImage: "pencil") }
                            Button(role: .destructive) { removing = w } label: { Label("Удалить", systemImage: "trash") }
                        }
                        Button { Task { do { try await API.shared.copyWorkout(id: w.id); await reload() } catch { self.error = error.localizedDescription } } } label: {
                            Label("Сделать копию", systemImage: "plus.square.on.square")
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if w.own {
                            Button(role: .destructive) { removing = w } label: { Label("Удалить", systemImage: "trash") }
                            Button { editing = EditTarget(id: w.id) } label: { Label("Изменить", systemImage: "pencil") }.tint(T.accent)
                        }
                    }
                    .listRowBackground(T.surface).listRowSeparatorTint(T.border)
                }
                if filtered.isEmpty && error.isEmpty {
                    Text(onlyMine && rows.contains(where: \.own) == false ? "Своих тренировок пока нет. Нажмите «+»." : "Ничего не найдено")
                        .foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("workouts-empty")
                }
            }
            .accessibilityIdentifier("workouts-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query)
            .navigationTitle("Тренировки")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Выйти", action: onLogout).accessibilityIdentifier("logout") }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = EditTarget(id: nil) } label: { Image(systemName: "plus") }.accessibilityIdentifier("workout-new")
                }
            }
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("error") } }
            .sheet(item: $editing) { t in WorkoutEditor(workoutId: t.id) { Task { await reload() } } }
            .confirmationDialog("Удалить тренировку?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let w = removing { Task { do { try await API.shared.deleteWorkout(id: w.id); await reload() } catch { self.error = error.localizedDescription } } }
                    removing = nil
                }
                Button("Отмена", role: .cancel) { removing = nil }
            } message: { Text(removing?.nameRu ?? "") }
            .task { await reload() }
            .refreshable { await reload() }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Все", !onlyMine && !onlyFav, id: "filter-all") { onlyMine = false; onlyFav = false }
                chip("Мои", onlyMine, id: "filter-mine") { onlyMine = true }
                chip("Избранное", onlyFav, id: "filter-fav") { onlyFav.toggle() }
                Rectangle().fill(T.border).frame(width: 1, height: 18)
                chip("Любая", level == 0, id: "level-0") { level = 0 }
                ForEach(1...5, id: \.self) { l in chip("\(l) ★", level == l, id: "level-\(l)") { level = l } }
            }
        }
    }

    private func chip(_ t: String, _ on: Bool, id: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? T.accent : T.surface, in: Capsule()).foregroundStyle(on ? .white : T.textSecondary)
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func start(_ w: WorkoutRow) {
        Task { do { try await startWorkout(m, w) } catch { self.error = error.localizedDescription } }
    }
}

/// Загрузить план тренировки и запустить её (из «Тренировок» и «Дневника»).
@MainActor func startWorkout(_ m: Model, _ w: WorkoutRow) async throws {
    let d = try await API.shared.planData(id: w.id)
    m.planTitle = w.nameRu
    guard m.install(planData: d, broadcast: true) else { throw NSError(domain: "turnik", code: 1, userInfo: [NSLocalizedDescriptionKey: "план не разобран"]) }
    m.act(.started)
}
