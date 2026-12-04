import SwiftUI
import AuthenticationServices
import TurnikEngine

@main struct TurnikApp: App {
    @StateObject private var model = Model()
    @AppStorage(AppLang.key) private var lang = ""   // смена языка пересобирает весь интерфейс
    @AppStorage(AppTheme.key) private var theme = "SYSTEM"
    var body: some Scene { WindowGroup { RootView(m: model).preferredColorScheme(AppTheme.scheme(theme)).tint(T.accent).environment(\.locale, AppLang.locale).id(lang) } }
}

struct RootView: View {
    @ObservedObject var m: Model
    @State private var loggedIn = TokenStore.token != nil

    var body: some View {
        content.onReceive(NotificationCenter.default.publisher(for: .turnikUnauthorized)) { _ in loggedIn = false }
            .sheet(item: $m.cardTarget) { WorkoutCardView(target: $0, m: m) }
            .task(id: loggedIn) {   // язык интерфейса — из профиля, как на сайте
                guard loggedIn, let me = try? await API.shared.me() else { return }
                AppLang.code = me.locale
                AppTheme.code = me.theme
            }
    }

    @ViewBuilder private var content: some View {
        if !loggedIn { LoginView { loggedIn = true } }
        else if m.state.status == .idle || m.state.status == .closed || m.state.status == .discarded {
            MainTabs(m: m) { TokenStore.token = nil; loggedIn = false }
        }
        else { WorkoutView(m: m, title: "iPhone").preferredColorScheme(.dark) }   // идущая тренировка всегда тёмная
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
            Text(tr("Тренировки на турнике и брусьях")).font(.subheadline).foregroundStyle(T.textSecondary).padding(.bottom, 12)
            if creating { field { TextField(tr("Имя"), text: $name).textInputAutocapitalization(.words).accessibilityIdentifier("login-name") } }
            field { TextField(tr("Почта"), text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled().accessibilityIdentifier("login-email") }
            field { SecureField(tr("Пароль"), text: $password).keyboardType(.asciiCapable).accessibilityIdentifier("login-password") }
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
                Text(busy ? tr("Подождите…") : creating ? tr("Создать аккаунт") : tr("Войти")).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 15).background(T.accent, in: RoundedRectangle(cornerRadius: 12))
            }.disabled(busy || email.isEmpty || password.isEmpty).accessibilityIdentifier("login-button")
            Button(creating ? tr("Уже есть аккаунт? Войти") : tr("Нет аккаунта? Создать")) { creating.toggle(); error = "" }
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
    @State private var filter = WorkoutFilterState()
    @State private var showFilters = false
    @State private var searchTask: Task<Void, Never>?
    @State private var editing: EditTarget?
    @State private var showVolume = false
    @State private var showLog = false
    @State private var removing: WorkoutRow?

    private struct EditTarget: Identifiable { let id: String?; var key: String { id ?? "new" } }

    /// Список уже отфильтрован и отсортирован сервером (название, упражнения внутри, мышцы, оборудование, сложность).
    var filtered: [WorkoutRow] { rows }

    private func reload() async {
        var f = filter; f.q = query; f.mine = onlyMine; f.fav = onlyFav
        do { rows = try await API.shared.searchWorkouts(f); error = "" }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        favs = Set((try? await API.shared.favoriteIDs("workouts")) ?? [])
    }

    private func debounced(_ ms: UInt64 = 250) {
        searchTask?.cancel()
        searchTask = Task { try? await Task.sleep(nanoseconds: ms * 1_000_000); if !Task.isCancelled { await reload() } }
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
                Section {
                    navCard(tr("Программы"), tr("план на недели"), "calendar", id: "nav-programs") { ProgramsView(m: m) }
                    navCard(tr("Комплексы упражнений"), tr("ролики"), "play.rectangle", id: "nav-complexes") { ComplexesView() }
                    navCard(tr("Тренировки пользователей"), tr("каталог сообщества"), "person.2", id: "nav-users") { ComingSoonView(icon: "person.2", title: tr("Тренировки пользователей"), text: tr("Тренировки сообщества переносятся из старого приложения.")) }
                    navCard(tr("Разминки и заминки"), tr("свои наборы"), "figure.flexibility", id: "nav-routines") { RoutinesHubView(m: m) }
                    HStack(spacing: 10) {
                        miniCard(tr("Сумма"), tr("цель на подходы"), "sum", id: "nav-volume") { ComingSoonView(icon: "sum", title: tr("Сумма"), text: tr("Цель на подходы переносится из старого приложения.")) }
                        miniCard(tr("Внести"), tr("вписать результат"), "square.and.pencil", id: "nav-log") { ComingSoonView(icon: "square.and.pencil", title: tr("Внести"), text: tr("Ручной ввод результата переносится из старого приложения.")) }
                    }
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)).listRowSeparator(.hidden)
                filters.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                ForEach(filtered) { w in
                    HStack(spacing: 8) {
                    Button { start(w) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(w.nameRu).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text)
                                if w.own { Text(tr("моя")).font(.system(size: 10, weight: .heavy)).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(T.accent.opacity(0.18), in: Capsule()).foregroundStyle(T.accent) }
                            }
                            HStack(spacing: 10) {
                                Label(tf("%@ мин", w.durationMinutes), systemImage: "clock")
                                Label(tf("сложность %@", w.difficulty), systemImage: "flame.fill").foregroundStyle(T.accent)
                            }.font(.caption).foregroundStyle(T.textSecondary)
                        }
                    }.accessibilityIdentifier("workout-\(w.slug)")
                    Spacer(minLength: 0)
                    Button { toggleFav(w.id) } label: {
                        Image(systemName: favs.contains(w.id) ? "heart.fill" : "heart").font(.system(size: 19))
                            .foregroundStyle(favs.contains(w.id) ? Color(red: 1, green: 0.30, blue: 0.43) : T.textSecondary).frame(width: 40, height: 40)
                    }.buttonStyle(.plain).accessibilityLabel(tr("В избранное")).accessibilityIdentifier("wfav-\(w.slug)")
                    }
                    .contextMenu {
                        if w.own {
                            Button { editing = EditTarget(id: w.id) } label: { Label(tr("Изменить"), systemImage: "pencil") }
                            Button(role: .destructive) { removing = w } label: { Label(tr("Удалить"), systemImage: "trash") }
                        }
                        Button { Task { do { try await API.shared.copyWorkout(id: w.id); await reload() } catch { self.error = error.localizedDescription } } } label: {
                            Label(tr("Сделать копию"), systemImage: "plus.square.on.square")
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if w.own {
                            Button(role: .destructive) { removing = w } label: { Label(tr("Удалить"), systemImage: "trash") }
                            Button { editing = EditTarget(id: w.id) } label: { Label(tr("Изменить"), systemImage: "pencil") }.tint(T.accent)
                        }
                    }
                    .listRowBackground(T.surface).listRowSeparatorTint(T.border)
                }
                if filtered.isEmpty && error.isEmpty {
                    Text(onlyMine && rows.contains(where: \.own) == false ? tr("Своих тренировок пока нет. Нажмите «+».") : tr("Ничего не найдено"))
                        .foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("workouts-empty")
                }
            }
            .accessibilityIdentifier("workouts-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query)
            .onChange(of: query) { _, _ in debounced() }
            .onChange(of: onlyMine) { _, _ in debounced(0) }
            .onChange(of: onlyFav) { _, _ in debounced(0) }
            .sheet(isPresented: $showFilters) { WorkoutFiltersSheet(state: $filter) { debounced(0) } }
            .navigationTitle(tr("Тренировки"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Выйти"), action: onLogout).accessibilityIdentifier("logout") }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button { showLog = true } label: { Text(tr("Внести")) }.accessibilityIdentifier("workout-log")
                        Button { showVolume = true } label: { Text(tr("Сумма")) }.accessibilityIdentifier("workout-volume")
                        Button { editing = EditTarget(id: nil) } label: { Image(systemName: "plus") }.accessibilityIdentifier("workout-new")
                    }
                }
            }
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("error") } }
            .fullScreenCover(isPresented: $showVolume) { VolumeView { showVolume = false } }
            .fullScreenCover(isPresented: $showLog) { LogView { showLog = false } }
            .sheet(item: $editing) { t in WorkoutEditor(workoutId: t.id) { Task { await reload() } } }
            .confirmationDialog(tr("Удалить тренировку?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) {
                    if let w = removing { Task { do { try await API.shared.deleteWorkout(id: w.id); await reload() } catch { self.error = error.localizedDescription } } }
                    removing = nil
                }
                Button(tr("Отмена"), role: .cancel) { removing = nil }
            } message: { Text(removing?.nameRu ?? "") }
            .task { await reload() }
            .refreshable { await reload() }
        }
    }

    private func navCard<D: View>(_ title: String, _ sub: String, _ icon: String, id: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 11) {
                Image(systemName: icon).foregroundStyle(T.accent).frame(width: 24)
                Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(T.text)
                Spacer()
                Text(sub).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.textSecondary)
            }
        }.accessibilityIdentifier(id).listRowBackground(T.surface)
    }

    private func miniCard<D: View>(_ title: String, _ sub: String, _ icon: String, id: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).foregroundStyle(T.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 14, weight: .heavy)).foregroundStyle(T.text)
                    Text(sub).font(.system(size: 11)).foregroundStyle(T.textSecondary)
                }
                Spacer(minLength: 0)
            }.padding(13).frame(maxWidth: .infinity).background(T.surface, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(T.border, lineWidth: 1))
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private var filters: some View {
        HStack(spacing: 8) {
            chip(tr("Все"), !onlyMine && !onlyFav, id: "filter-all") { onlyMine = false; onlyFav = false }
            chip(tr("Мои"), onlyMine, id: "filter-mine") { onlyMine.toggle() }
            chip(tr("Избранное"), onlyFav, id: "filter-fav") { onlyFav.toggle() }
            Spacer(minLength: 0)
            Button { showFilters = true } label: {
                Label(filter.count > 0 ? "\(tr("Фильтры")) · \(filter.count)" : tr("Фильтры"), systemImage: "line.3.horizontal.decrease.circle")
                    .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 6)
                    .background(filter.count > 0 ? T.accent : T.surface, in: Capsule()).foregroundStyle(filter.count > 0 ? .white : T.textSecondary)
            }.buttonStyle(.plain).accessibilityIdentifier("filters-open")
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
@MainActor func startWorkout(_ m: Model, _ w: WorkoutRow) async throws { try await startWorkout(m, id: w.id, title: w.nameRu) }

/// Открывает карточку тренировки: там выбираются разминка и заминка, и по кнопке «Начать» идёт старт.
@MainActor func startWorkout(_ m: Model, id: String, title: String) async throws {
    m.cardTarget = CardTarget(id: id, title: title)
}
