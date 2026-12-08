import SwiftUI

/// Экран «Тренировки»: найти и начать. Верх — разделы одной строкой, ниже фильтры и список с плотными строками.
/// Редкое (программы, комплексы, сообщество, наборы) на втором плане; создание и ввод — в меню «+».
struct WorkoutsView: View {
    @ObservedObject var m: Model
    var onLogout: () -> Void

    private enum Destination: Hashable { case programs, complexes, community, routines }

    @State private var askDiscardStale = false
    @State private var exCatalog: [ExerciseItem] = []
    /// Упражнения, чьё название содержит введённое: тап превращает их в фильтр «в тренировке есть это упражнение».
    private var exerciseHints: [ExerciseItem] {
        let q = query.lowercased().replacingOccurrences(of: "ё", with: "е").trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return [] }
        return exCatalog.filter { !filter.exercises.contains($0.id) && $0.nameRu.lowercased().replacingOccurrences(of: "ё", with: "е").contains(q) }.prefix(4).map { $0 }
    }
    @State private var rows: [WorkoutRow] = []
    @State private var query = ""
    @State private var error = ""
    @State private var onlyMine = false
    @State private var onlyFav = WorkoutFilterState.load().fav
    @State private var favs: Set<String> = []
    @State private var filter = WorkoutFilterState.load()
    @State private var showFilters = false
    @State private var total = 0
    @State private var cats: [FilterOptions.Cat] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var editing: EditTarget?
    @State private var showVolume = false
    @State private var showLog = false
    @State private var removing: WorkoutRow?
    @State private var destination: Destination?
    @State private var loaded = false

    private struct EditTarget: Identifiable { let id: String?; var key: String { id ?? "new" } }

    private var filtersActive: Bool { filter.count > 0 || onlyFav || onlyMine || !query.isEmpty }

    // MARK: Данные

    private func reload() async {
        var f = filter; f.q = query; f.mine = onlyMine; f.fav = onlyFav
        do { rows = try await API.shared.searchWorkouts(f); error = "" }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        loaded = true
        favs = Set((try? await API.shared.favoriteIDs("workouts")) ?? [])
        if !filtersActive { total = rows.count }
        else if let all = try? await API.shared.searchWorkouts(WorkoutFilterState()) { total = all.count }
        if cats.isEmpty { cats = (try? await API.shared.filterOptions().categories) ?? [] }
    }

    private func debounced(_ ms: UInt64 = 250) {
        searchTask?.cancel()
        searchTask = Task { try? await Task.sleep(nanoseconds: ms * 1_000_000); if !Task.isCancelled { await reload() } }
    }

    private func resetAll() { filter.clear(); query = ""; onlyFav = false; onlyMine = false; debounced(0) }

    private func toggleFav(_ id: String) {
        let was = favs.contains(id)
        if was { favs.remove(id) } else { favs.insert(id) }
        Task {
            do { if try await API.shared.toggleFavorite("workouts", id: id) { favs.insert(id) } else { favs.remove(id) } }
            catch { if was { favs.insert(id) } else { favs.remove(id) }; self.error = errorText(error) }
        }
    }

    private func start(_ w: WorkoutRow) {
        Task { do { try await startWorkout(m, w) } catch { self.error = error.localizedDescription } }
    }

    private var countText: String {
        if total == 0 || rows.count == total { return tf("%@ %@", total, plural(total, tr("тренировка"), tr("тренировки"), tr("тренировок"))) }
        return tf("%@ из %@", rows.count, total)
    }

    // MARK: Экран

    var body: some View {
        NavigationStack {
            List {
                if m.minimized { VStack(spacing: 8) { continueCard; if m.staleOnLaunch { staleActions } }.listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)).listRowBackground(Color.clear).listRowSeparator(.hidden) }
                sectionsStrip.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)).listRowSeparator(.hidden)
                filterBar.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)).listRowSeparator(.hidden)
                Section {
                    ForEach(rows) { w in
                        Button { start(w) } label: { CatalogRow(w: w, fav: favs.contains(w.id)) { toggleFav(w.id) } }
                            .buttonStyle(.plain).accessibilityIdentifier("workout-\(w.slug)")
                            .listRowBackground(T.surface).listRowSeparatorTint(T.border)
                            .swipeActions(edge: .leading) {
                                Button { toggleFav(w.id) } label: { Label(favs.contains(w.id) ? tr("Убрать из избранного") : tr("В избранное"), systemImage: favs.contains(w.id) ? "heart.slash" : "heart") }
                                    .tint(Color(red: 1, green: 0.30, blue: 0.43))
                            }
                            .swipeActions(edge: .trailing) {
                                if w.own {
                                    Button(role: .destructive) { removing = w } label: { Label(tr("Удалить"), systemImage: "trash") }
                                    Button { editing = EditTarget(id: w.id) } label: { Label(tr("Изменить"), systemImage: "pencil") }.tint(T.accent)
                                }
                            }
                            .contextMenu {
                                if w.own {
                                    Button { editing = EditTarget(id: w.id) } label: { Label(tr("Изменить"), systemImage: "pencil") }
                                    Button(role: .destructive) { removing = w } label: { Label(tr("Удалить"), systemImage: "trash") }
                                }
                                Button { Task { do { try await API.shared.copyWorkout(id: w.id); await reload() } catch { self.error = errorText(error) } } } label: {
                                    Label(tr("Сделать копию"), systemImage: "plus.square.on.square")
                                }
                            }
                    }
                } header: {
                    HStack {
                        Text(countText).accessibilityIdentifier("workouts-count")
                        Spacer()
                        if filtersActive { Button(tr("Сбросить"), action: resetAll).accessibilityIdentifier("workouts-reset-top") }
                    }.font(.subheadline.weight(.semibold)).textCase(nil).foregroundStyle(T.textSecondary)
                }
            }
            .listStyle(.insetGrouped)
            .confirmationDialog(tr("Удалить эту тренировку?"), isPresented: $askDiscardStale, titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) { m.act(.discarded) }
                Button(tr("Отмена"), role: .cancel) {}
            } message: { Text(tr("Записать её в историю будет уже нельзя.")) }
            .accessibilityIdentifier("workouts-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .overlay { overlayState }
            .searchable(text: $query, prompt: tr("Название, упражнение или мышцы"))
            .searchSuggestions {
                ForEach(exerciseHints) { e in
                    Button {
                        if !filter.exercises.contains(e.id) { filter.exercises.append(e.id) }
                        filter.exerciseNames[e.id] = e.nameRu
                        query = ""; debounced(0)
                    } label: { Label(tf("Тренировки с упражнением: %@", e.nameRu), systemImage: "figure.strengthtraining.traditional") }
                        .accessibilityIdentifier("sug-\(e.id)")
                }
            }
            .onChange(of: query) { _, _ in debounced() }
            .onChange(of: onlyMine) { _, _ in debounced(0) }
            .onChange(of: onlyFav) { _, v in filter.fav = v; filter.save(); debounced(0) }
            .onChange(of: filter) { _, f in f.save() }
            .navigationTitle(tr("Тренировки"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { editing = EditTarget(id: nil) } label: { Label(tr("Своя тренировка"), systemImage: "plus") }.accessibilityIdentifier("workout-new")
                        Button { showLog = true } label: { Label(tr("Внести результат"), systemImage: "square.and.pencil") }.accessibilityIdentifier("workout-log")
                        Button { showVolume = true } label: { Label(tr("Сумма: цель на подходы"), systemImage: "sum") }.accessibilityIdentifier("workout-volume")
                    } label: { Image(systemName: "plus") }.accessibilityLabel(tr("Добавить")).accessibilityIdentifier("workout-add")
                }
            }
            .navigationDestination(item: $destination) { d in
                switch d {
                case .programs: ProgramsView(m: m)
                case .complexes: ComplexesView()
                case .community: CommunityWorkoutsView(m: m)
                case .routines: RoutinesHubView(m: m)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .turnikBackOnline)) { _ in Task { await reload() } }
            .sheet(isPresented: $showFilters) { WorkoutFiltersSheet(state: $filter, found: rows.count) { debounced(0) } }
            .fullScreenCover(isPresented: $showVolume) { VolumeView { showVolume = false } }
            .fullScreenCover(isPresented: $showLog) { LogView { showLog = false } }
            .sheet(item: $editing) { t in WorkoutEditor(workoutId: t.id) { Task { await reload() } } }
            .confirmationDialog(tr("Удалить тренировку?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) {
                    if let w = removing { Task { do { try await API.shared.deleteWorkout(id: w.id); await reload() } catch { self.error = errorText(error) } } }
                    removing = nil
                }
                Button(tr("Отмена"), role: .cancel) { removing = nil }
            } message: { Text(removing?.nameRu ?? "") }
            .task { await reload(); if exCatalog.isEmpty { exCatalog = (try? await API.shared.exerciseCatalog()) ?? [] } }
            .refreshable { await reload() }
        }
    }

    @ViewBuilder private var overlayState: some View {
        if !error.isEmpty && rows.isEmpty {
            ContentUnavailableView { Label(tr("Не удалось загрузить"), systemImage: "wifi.exclamationmark") } description: { Text(error) } actions: {
                Button(tr("Повторить")) { Task { await reload() } }
            }
        } else if loaded && rows.isEmpty {
            ContentUnavailableView {
                Label(onlyMine && !filtersActiveBeyondMine ? tr("Своих тренировок пока нет") : tr("Ничего не найдено"), systemImage: "magnifyingglass")
            } description: {
                Text(onlyMine && !filtersActiveBeyondMine ? tr("Нажмите «+» и соберите свою.") : tr("Попробуйте убрать часть фильтров."))
            } actions: {
                if filtersActive { Button(tr("Сбросить"), action: resetAll).buttonStyle(.borderedProminent).accessibilityIdentifier("workouts-reset") }
            }
        }
    }

    private var filtersActiveBeyondMine: Bool { filter.count > 0 || onlyFav || !query.isEmpty }

    // MARK: Продолжить свёрнутую тренировку

    private var continueCard: some View {
        let total = m.session.plan.count
        let pos = min(m.state.stepIndex + 1, max(total, 1))
        return Button { m.minimized = false } label: {
            HStack(spacing: 12) {
                Image(systemName: m.state.status == .paused ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 30))
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.planTitle.isEmpty ? tr("Тренировка идёт") : m.planTitle).font(.headline).lineLimit(1)
                    Text(tf("Шаг %@ из %@ · %@", pos, total, m.state.status == .paused ? tr("пауза") : tr("идёт"))).font(.subheadline).opacity(0.9)
                }
                Spacer()
                Text(tr("Продолжить")).font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 64)
            .background(T.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }.buttonStyle(.plain).accessibilityIdentifier("continue-workout")
    }

    /// Брошенная тренировка: записать сделанное или выбросить, не заходя в плеер.
    private var staleActions: some View {
        HStack(spacing: 8) {
            Button { m.minimized = false; m.act(.finished) } label: { Label(tr("Записать в историю"), systemImage: "checkmark").frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.bordered).accessibilityIdentifier("stale-save")
            Button(role: .destructive) { askDiscardStale = true } label: { Label(tr("Удалить"), systemImage: "trash").frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.bordered).accessibilityIdentifier("stale-discard")
        }
    }

    // MARK: Разделы одной строкой

    private var sectionsStrip: some View {
        HStack(spacing: 8) {
            sectionButton(tr("Программы"), "calendar", .programs, id: "nav-programs")
            sectionButton(tr("Комплексы"), "play.rectangle", .complexes, id: "nav-complexes")
            sectionButton(tr("Сообщество"), "person.2", .community, id: "nav-users")
            sectionButton(tr("Разминки"), "figure.flexibility", .routines, id: "nav-routines")
        }.padding(.horizontal, 16).padding(.vertical, 2)
    }

    private func sectionButton(_ title: String, _ icon: String, _ d: Destination, id: String) -> some View {
        Button { destination = d } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(T.text).frame(maxWidth: .infinity, minHeight: 48)
            .background(T.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(T.border, lineWidth: 1))
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityIdentifier(id)
    }

    // MARK: Фильтры

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { showFilters = true } label: {
                        Image(systemName: "line.3.horizontal.decrease").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44)
                            .background(filter.count > 0 ? T.accent : T.surface, in: Circle()).foregroundStyle(filter.count > 0 ? .white : T.text)
                            .overlay(alignment: .topTrailing) {
                                if filter.count > 0 {
                                    Text("\(filter.count)").font(.system(size: 11, weight: .bold)).foregroundStyle(T.accent)
                                        .frame(minWidth: 18, minHeight: 18).background(.white, in: Circle()).overlay(Circle().stroke(T.accent, lineWidth: 1.5)).offset(x: 4, y: -4)
                                }
                            }
                    }.buttonStyle(.plain).accessibilityLabel(filter.count > 0 ? "\(tr("Фильтры")) · \(filter.count)" : tr("Фильтры")).accessibilityIdentifier("filters-open")
                    Button { onlyFav.toggle() } label: {
                        Image(systemName: onlyFav ? "heart.fill" : "heart").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44)
                            .background(onlyFav ? Color(red: 1, green: 0.30, blue: 0.43) : T.surface, in: Circle()).foregroundStyle(onlyFav ? .white : T.text)
                    }.buttonStyle(.plain).accessibilityLabel(tr("Избранное")).accessibilityIdentifier("cat-fav")
                    catChip(tr("Все"), filter.categories.isEmpty, id: "cat-all") { filter.categories = []; onlyFav = false; onlyMine = false; debounced(0) }
                    catChip(tr("Мои"), onlyMine, id: "filter-mine") { onlyMine.toggle() }
                    ForEach(cats) { c in
                        catChip(c.nameRu, filter.categories.contains(c.id), id: "cat-\(c.id)") {
                            if filter.categories.contains(c.id) { filter.categories.remove(c.id) } else { filter.categories.insert(c.id) }
                            debounced(0)
                        }
                    }
                }.padding(.horizontal, 16)
            }
            if filter.difficulty.count + filter.equipment.count + filter.formats.count + filter.exercises.count > 0 { activeTags }
        }
    }

    private func catChip(_ t: String, _ on: Bool, id: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                .background(on ? T.accent.opacity(0.22) : T.surface, in: Capsule())
                .overlay(Capsule().stroke(on ? T.accent : T.border, lineWidth: 1)).foregroundStyle(on ? T.accent : T.text)
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    /// Выбранные в окне фильтров условия видны снаружи и снимаются одним тапом.
    private var activeTags: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(filter.formats).sorted(), id: \.self) { f in tag(formatStyle(f).label) { filter.formats.remove(f); debounced(0) } }
                ForEach(Array(filter.difficulty).sorted(), id: \.self) { d in tag("\(tr("сложность")) \(d)") { filter.difficulty.remove(d); debounced(0) } }
                ForEach(Array(filter.equipment).sorted(), id: \.self) { e in tag(e) { filter.equipment.remove(e); debounced(0) } }
                ForEach(filter.exercises, id: \.self) { id in
                    tag(filter.exerciseNames[id] ?? "…") { filter.exercises.removeAll { $0 == id }; filter.exerciseNames[id] = nil; debounced(0) }
                }
            }.padding(.horizontal, 16)
        }
    }

    private func tag(_ t: String, _ remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: 6) { Text(t); Image(systemName: "xmark").font(.system(size: 11, weight: .heavy)) }
                .font(.footnote.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 36)
                .background(T.accent, in: Capsule()).foregroundStyle(.white)
        }.buttonStyle(.plain).accessibilityLabel("\(tr("Убрать")): \(t)")
    }
}
