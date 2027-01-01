import Combine
import SwiftUI

/// Экран «Тренировки»: найти и начать. Верх — начатая, «Сумма» и разделы строкой, ниже избранное и форматы кнопками и весь список.
/// Редкое (программы, комплексы, сообщество, наборы) на втором плане; создание и ввод — в меню «+».
struct WorkoutsView: View {
    @ObservedObject var m: Model
    var onLogout: () -> Void

    private enum Destination: Hashable { case programs, complexes, community, routines }

    @State private var askDiscardStale = false
    @State private var exCatalog: [ExerciseItem] = []
    /// Упражнения, чьё название содержит введённое: тап превращает их в фильтр «в тренировке есть это упражнение».
    /// Считаются при смене запроса, а не при каждой перерисовке: во время тренировки экран перерисовывается постоянно.
    @State private var exerciseHints: [ExerciseItem] = []
    private func updateHints() {
        guard query.trimmingCharacters(in: .whitespaces).count >= 2 else { if !exerciseHints.isEmpty { exerciseHints = [] }; return }
        exerciseHints = Array(exCatalog.filter { !filter.exercises.contains($0.id) }.matching(query, minScore: 40).prefix(4))
    }
    @State private var rows: [WorkoutRow] = []
    @State private var query = ""
    @State private var error = ""
    @AppStorage("workouts.onlyMine") private var onlyMine = false
    @State private var onlyFav = WorkoutFilterState.load().fav
    @State private var favs: Set<String> = []
    @State private var filter = WorkoutFilterState.load()
    @State private var showFilters = false
    @State private var total = 0
    @State private var cats: [FilterOptions.Cat] = []
    @State private var gear: [String: String] = [:]   // снаряжение: код → название для меток
    @State private var searchTask: Task<Void, Never>?
    @State private var editing: EditTarget?
    @State private var showVolume = false
    @State private var showChallenge = false
    @State private var challengeTick = 0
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
        catch { if !Task.isCancelled { self.error = loadText(error) } }
        loaded = true
        favs = Set((try? await API.shared.favoriteIDs("workouts")) ?? [])
        if !filtersActive { total = rows.count }
        else if let all = try? await API.shared.searchWorkouts(WorkoutFilterState()) { total = all.count }
        if cats.isEmpty, let o = try? await API.shared.filterOptions() { cats = o.categories; gear = Dictionary(o.places.flatMap(\.items).map { ($0.slug, $0.nameRu) }, uniquingKeysWith: { a, _ in a }) }
    }

    /// Связь вернулась или своя версия тренировки изменилась.
    private static let changed = NotificationCenter.default.publisher(for: .turnikBackOnline).merge(with: NotificationCenter.default.publisher(for: .turnikVersionSaved))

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
        Task { do { try await startWorkout(m, w) } catch { self.error = loadText(error) } }
    }

    private var countText: String {
        if total == 0 || rows.count == total { return tf("%@ %@", total, plural(total, tr("тренировка"), tr("тренировки"), tr("тренировок"))) }
        return tf("%@ из %@", rows.count, total)
    }

    /// Подсказки по упражнениям — полосой над найденным: системные .searchSuggestions ложились поверх тренировок и не давали нажать.
    private var hintStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(exerciseHints) { e in
                    Button {
                        if !filter.exercises.contains(e.id) { filter.exercises.append(e.id) }
                        filter.exerciseNames[e.id] = e.nameRu
                        query = ""; debounced(0)
                    } label: {
                        ExerciseNameLabel(name: tf("Тренировки с упражнением: %@", e.nameRu), aliases: e.aliases, query: query)
                            .font(.footnote.weight(.semibold)).lineLimit(1).fixedSize()
                            .padding(.horizontal, 12).frame(minHeight: 44)
                            .background(T.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain).accessibilityIdentifier("sug-\(e.id)")
                }
            }.padding(.horizontal, 16).padding(.vertical, 4)
        }
    }

    // MARK: Экран

    var body: some View {
        NavigationStack {
            List {
                titleRow.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16)).listRowSeparator(.hidden)
                if m.minimized { VStack(spacing: 8) { continueCard; if m.staleOnLaunch { staleActions } }.listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)).listRowBackground(Color.clear).listRowSeparator(.hidden) }
                sumCard.listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)).listRowBackground(Color.clear).listRowSeparator(.hidden)
                ChallengesBlock(compact: true).id(challengeTick).listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)).listRowBackground(Color.clear).listRowSeparator(.hidden)
                sectionsStrip.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)).listRowSeparator(.hidden)
                filterBar.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)).listRowSeparator(.hidden)
                countRow.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 8)).listRowSeparator(.hidden)
                if !exerciseHints.isEmpty { hintStrip.listRowBackground(Color.clear).listRowInsets(EdgeInsets()).listRowSeparator(.hidden) }
                Section {
                    ForEach(rows) { w in
                        Button { start(w) } label: { CatalogRow(w: w, fav: favs.contains(w.id)) { toggleFav(w.id) } }
                            .buttonStyle(.plain).accessibilityIdentifier("workout-\(w.slug)")
                            .listRowBackground(T.bg).listRowSeparatorTint(T.border).listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 8))
                            .swipeActions(edge: .leading) {
                                Button { toggleFav(w.id) } label: { Label(favs.contains(w.id) ? tr("Убрать из избранного") : tr("В избранное"), systemImage: favs.contains(w.id) ? "heart.slash" : "heart") }
                                    .tint(T.heart)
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
                                Button { Task { do { _ = try await CardDrafts.copy(w.id); await reload() } catch { self.error = errorText(error) } } } label: {
                                    Label(tr("Сделать копию"), systemImage: "plus.square.on.square")
                                }
                            }
                    }
                }
            }
            .listStyle(.plain)
            .confirmationDialog(tr("Удалить эту тренировку?"), isPresented: $askDiscardStale, titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) { m.act(.discarded) }
                Button(tr("Отмена"), role: .cancel) {}
            } message: { Text(tr("Записать её в историю будет уже нельзя.")) }
            .accessibilityIdentifier("workouts-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .overlay { overlayState }
            .searchable(text: $query, prompt: tr("Название, упражнение или мышцы"))
            .onChange(of: query) { _, _ in updateHints(); debounced() }
            .onChange(of: onlyMine) { _, _ in debounced(0) }
            .onChange(of: onlyFav) { _, v in filter.fav = v; filter.save(); debounced(0) }
            .onChange(of: filter) { _, f in f.save(); updateHints() }
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $destination) { d in
                switch d {
                case .programs: ProgramsView(m: m)
                case .complexes: ComplexesView()
                case .community: CommunityWorkoutsView(m: m)
                case .routines: RoutinesHubView(m: m, list: [.warmup, .cooldown], title: tr("Разминки и заминки"))
                }
            }
            .onReceive(Self.changed) { _ in debounced() }
            .sheet(isPresented: $showFilters) { WorkoutFiltersSheet(state: $filter, found: rows.count) { debounced(0) } }
            .fullScreenCover(isPresented: $showVolume) { VolumeView(m: m) { showVolume = false } }
            .sheet(isPresented: $showChallenge) { NewChallengeView { challengeTick += 1 } }
            .fullScreenCover(isPresented: $showLog) { LogView { showLog = false } }
            .sheet(item: $editing) { t in WorkoutEditor(workoutId: t.id) { Task { await reload() } } }
            .confirmationDialog(tr("Удалить тренировку?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) {
                    if let w = removing { Task { do { try await API.shared.deleteWorkout(id: w.id); await reload() } catch { self.error = errorText(error) } } }
                    removing = nil
                }
                Button(tr("Отмена"), role: .cancel) { removing = nil }
            } message: { Text(removing?.nameRu ?? "") }
            .task { await reload(); if exCatalog.isEmpty { exCatalog = (try? await API.shared.exerciseCatalog()) ?? []; updateHints() } }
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
                if filtersActive { Button(tr("Сбросить"), action: resetAll).buttonStyle(.borderedProminent).tint(T.accent).accessibilityIdentifier("workouts-reset") }
            }
        }
    }

    private var filtersActiveBeyondMine: Bool { filter.count > 0 || onlyFav || !query.isEmpty }

    /// Заголовок по макету: планка и название слева, оранжевая «+» справа (создать, внести, сумма).
    private var titleRow: some View {
        HStack(alignment: .bottom) {
            PlankTitle(text: tr("Тренировки"), size: 36)
            Spacer(minLength: 8)
            Menu {
                Button { editing = EditTarget(id: nil) } label: { Label(tr("Своя тренировка"), systemImage: "plus") }.accessibilityIdentifier("workout-new")
                Button { showLog = true } label: { Label(tr("Внести результат"), systemImage: "square.and.pencil") }.accessibilityIdentifier("workout-log")
                Button { showVolume = true } label: { Label(tr("Сумма: набрать общее число"), systemImage: "sum") }.accessibilityIdentifier("workout-volume")
                Button { showChallenge = true } label: { Label(tr("Челлендж: цель на много дней"), systemImage: "flag.checkered") }.accessibilityIdentifier("workout-challenge")
            } label: {
                Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(T.onAccent)
                    .frame(width: 48, height: 48).background(T.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }.accessibilityLabel(tr("Добавить")).accessibilityIdentifier("workout-add")
        }.frame(minHeight: 56)
    }

    /// «Сумма» — сразу на виду (владелец, 31.12.2026).
    private var sumCard: some View {
        let left = SumCarry.all()
        return Button { showVolume = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "sum").font(.system(size: 20, weight: .bold)).foregroundStyle(T.accentText).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Сумма")).font(.system(size: 17, weight: .bold)).foregroundStyle(T.text)
                    Text(left.isEmpty ? tr("Набрать общее число: например, 1000 отжиманий") : tf("Осталось: %@", SumCarry.line(left)))
                        .font(.system(size: 13)).foregroundStyle(T.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(T.textSecondary)
            }.padding(.horizontal, 14).padding(.vertical, 12).background(T.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }.buttonStyle(.plain).accessibilityIdentifier("workouts-sum")
    }

    // MARK: Продолжить свёрнутую тренировку

    private var continueCard: some View {
        let total = m.plan.count
        let pos = min(m.state.stepIndex + 1, max(total, 1))
        return Button { m.minimized = false } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Идёт тренировка")).font(.system(size: 12, weight: .heavy)).tracking(1.4).textCase(.uppercase)
                    Text(m.planTitle.isEmpty ? tr("Тренировка идёт") : m.planTitle).font(.display(22, .bold)).textCase(.uppercase).lineLimit(2).minimumScaleFactor(0.8)
                    Text(tf("Шаг %@ из %@ · %@", pos, total, m.state.status == .paused ? tr("пауза") : tr("идёт"))).font(.system(size: 13, weight: .semibold))
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: m.state.status == .paused ? "pause.fill" : "play.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(T.accentText)
                    .frame(width: 56, height: 56).background(T.onAccent, in: Circle())
                    .accessibilityHidden(true)
            }
            .foregroundStyle(T.onAccent).padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity)
            .background(T.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        HStack(spacing: 6) {
            sectionButton(tr("Программы"), .programs, id: "nav-programs")
            sectionButton(tr("Комплексы"), .complexes, id: "nav-complexes")
            sectionButton(tr("Сообщество"), .community, id: "nav-users")
            sectionButton(tr("Разминки"), .routines, id: "nav-routines")
        }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 2)
    }

    private func sectionButton(_ title: String, _ d: Destination, id: String) -> some View {
        Button { destination = d } label: { Text(title) }
            .buttonStyle(PillStyle()).accessibilityLabel(title).accessibilityIdentifier(id)
    }

    private var countRow: some View {
        HStack(spacing: 0) {
            Text(countText).textCase(.uppercase).accessibilityIdentifier("workouts-count")
            Spacer(minLength: 8)
            if filtersActive { Button(tr("Сбросить"), action: resetAll).padding(.horizontal, 6).frame(minHeight: 44).accessibilityIdentifier("workouts-reset-top") }
            toggleText(tr("Мои"), onlyMine, id: "filter-mine") { onlyMine.toggle() }
        }.font(.system(size: 13, weight: .bold)).tracking(0.4).foregroundStyle(T.textSecondary).frame(minHeight: 44)
    }

    /// Текстовый переключатель в строке со счётом («Избранное», «Мои»): цель нажатия 44 pt.
    private func toggleText(_ t: String, _ on: Bool, id: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).foregroundStyle(on ? T.accentText : T.textSecondary).padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
                .overlay(alignment: .bottom) { if on { Rectangle().fill(T.accent).frame(height: 2).padding(.horizontal, 8) } }
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Фильтры

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { showFilters = true } label: {
                        Image(systemName: "line.3.horizontal.decrease").font(.system(size: 16, weight: .semibold)).frame(width: 48, height: 48)
                            .background(filter.count > 0 ? T.accent : T.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(filter.count > 0 ? T.accent : T.border, lineWidth: 1.5))
                            .foregroundStyle(filter.count > 0 ? T.onAccent : T.text)
                            .overlay(alignment: .topTrailing) {
                                if filter.count > 0 {
                                    Text("\(filter.count)").font(.system(size: 11, weight: .bold)).foregroundStyle(T.accentText)
                                        .frame(minWidth: 18, minHeight: 18).background(T.onAccent, in: Circle()).overlay(Circle().stroke(T.accent, lineWidth: 1.5)).offset(x: 4, y: -4)
                                }
                            }
                    }.buttonStyle(.plain).accessibilityLabel(filter.count > 0 ? "\(tr("Фильтры")) · \(filter.count)" : tr("Фильтры")).accessibilityIdentifier("filters-open")
                    catChip(tr("Все"), filter.formats.isEmpty && filter.categories.isEmpty && !onlyFav && !onlyMine, id: "cat-all") { filter.formats = []; filter.categories = []; onlyFav = false; onlyMine = false; debounced(0) }
                    catChip(tr("Избранное"), onlyFav, id: "cat-fav") { onlyFav.toggle() }
                    // Форматы кнопками (владелец, 31.12.2026); категории — в окне фильтров.
                    ForEach(Self.formats, id: \.self) { f in
                        catChip(formatStyle(f).label, filter.formats.contains(f), id: "format-\(f)") {
                            if filter.formats.contains(f) { filter.formats.remove(f) } else { filter.formats.insert(f) }
                            debounced(0)
                        }
                    }
                }.padding(.horizontal, 16)
            }
            if filter.difficulty.count + filter.equipment.count + filter.categories.count + filter.exercises.count > 0 || filter.sort != nil || filter.duration != nil { activeTags }
        }
    }

    static let formats = ["CIRCUIT", "SETS_REPS", "LADDER", "VOLUME", "MAX_REPS", "AMRAP", "EMOM", "TABATA"]

    private func catChip(_ t: String, _ on: Bool, id: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                .background(on ? T.accent.opacity(0.22) : T.surface, in: Capsule())
                .overlay(Capsule().stroke(on ? T.accent : T.border, lineWidth: 1)).foregroundStyle(on ? T.accentText : T.text)
        }.buttonStyle(.plain).accessibilityIdentifier(id).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Выбранные в окне фильтров условия видны снаружи и снимаются одним тапом.
    private var activeTags: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let s = WorkoutOrder.sorts.first(where: { $0.0 == filter.sort }) { tag(tr(s.1)) { filter.sort = nil; debounced(0) } }
                if let d = WorkoutOrder.durations.first(where: { $0.0 == filter.duration }) { tag(tr(d.1)) { filter.duration = nil; debounced(0) } }
                ForEach(Array(filter.categories).sorted(), id: \.self) { c in tag(cats.first { $0.id == c }?.nameRu ?? tr("Категория")) { filter.categories.remove(c); debounced(0) } }
                ForEach(Array(filter.difficulty).sorted(), id: \.self) { d in tag("\(tr("сложность")) \(d)") { filter.difficulty.remove(d); debounced(0) } }
                ForEach(Array(filter.equipment).sorted(), id: \.self) { e in tag(gear[e] ?? tr("Снаряжение")) { filter.equipment.remove(e); debounced(0) } }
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
                .background(T.accent, in: Capsule()).foregroundStyle(T.onAccent)
        }.buttonStyle(.plain).accessibilityLabel("\(tr("Убрать")): \(t)")
    }
}
