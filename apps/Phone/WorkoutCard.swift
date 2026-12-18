import SwiftUI
import TurnikEngine

struct CardOption: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let totalSec: Int
    let items: Int
    let isDefault: Bool
}

struct CardPhase: Decodable {
    var include: Bool
    var selected: String?
    let options: [CardOption]
}

/// Упражнение основной части на карточке; правится на месте, как на странице тренировки в старом приложении.
struct CardItem: Decodable, Identifiable, Equatable {
    struct Ex: Decodable, Equatable { let id: String; let nameRu: String; let nameEn: String?; let exerciseType: String? }
    var id: String
    var exercise: Ex
    var sets: Int?
    var reps: Int?
    var durationSec: Int?
    var restSec: Int?

    var isTime: Bool { exercise.exerciseType == "TIME" || ((durationSec ?? 0) > 0 && (reps ?? 0) == 0) }
    var line: String {
        let s = max(sets ?? 1, 1)
        let v = isTime ? "\(durationSec ?? 0) \(tr("с"))" : "\(reps ?? 0)"
        return s > 1 ? "\(s) × \(v)" : (isTime ? v : "× \(v)")
    }
}

/// Вкладка «Аналитика»: мышцы, сложность, рекорды и сравнение с прошлым разом (GET /v1/workouts/{id}/stats).
struct CardStats: Decodable {
    struct Item: Decodable, Identifiable { let name: String; let isTime: Bool; let value: Int; let delta: Int?; var id: String { name } }
    struct Compare: Decodable { let date: Date; let durationSec: Int; let prevDurationSec: Int?; let hasPrev: Bool; let progressPct: Int?; let items: [Item] }
    let targetMuscles: [String]
    let difficulty: Int
    let timesCompleted: Int
    let bestDurationSec: Int?
    let lastCompletedAt: Date?
    let comparison: Compare?
    struct Entry: Decodable { let name: String; let reps: [Int] }
    struct Run: Decodable, Identifiable { let date: Date; let items: [Entry]; var id: Date { date } }
    let history: [Run]

    static func load(id: String) async throws -> CardStats {
        let d = JSONDecoder(); d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let v = f.date(from: s) { return v }
            f.formatOptions = [.withInternetDateTime]
            if let v = f.date(from: s) { return v }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: s))
        }
        return try d.decode(CardStats.self, from: try await API.shared.get("v1/workouts/\(id)/stats"))
    }
}

struct CardData: Decodable {
    let name: String
    var cycles: Int
    let cycleRestSec: Int
    var main: [CardItem]
    var warmup: CardPhase
    var cooldown: CardPhase
    var hasVersion: Bool
    var own: Bool?          // это моя тренировка: можно решить, кто её видит
    var visibility: String? // PRIVATE | PUBLIC | CATALOG
    var description: String?
    var difficulty: Int?
    var imageUrl: String?
    var format: String?
    var durationMinutes: Int?
    struct BasedOn: Decodable { let id: String; let name: String }
    var basedOn: BasedOn?
}

/// Карточка тренировки перед стартом: видно, что делать; упражнения, круги и отдых правятся здесь,
/// разминка и заминка уже выбраны так, как человек делал раньше.
struct WorkoutCardView: View {
    let target: CardTarget
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var card: CardData?
    @State private var error = ""
    @State private var starting = false
    /// Другой формат этой тренировки, выбранный человеком; пусто — как записана.
    @State private var format = ""
    @State private var dirty = false
    @State private var editing: CardItem?
    @State private var replacing: CardItem?
    @State private var adding = false
    @State private var reorder = false
    @State private var visError = ""
    @State private var isFav = false
    @State private var askDelete = false
    @State private var note = ""
    @State private var tab = 0
    @State private var stats: CardStats?
    /// Наборы, сделанные «по умолчанию» с этой карточки: warmup/cooldown → id набора.
    @State private var madeDefault: [String: String] = [:]

    var body: some View {
        NavigationStack {
            Group {
                if let c = card { content(c) }
                else if error.isEmpty { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                else { errorView }
            }
            .background(T.bg)
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Закрыть")) { dismiss() }.accessibilityIdentifier("card-close") }
                ToolbarItem(placement: .topBarTrailing) {
                    if let c = card {
                        HStack(spacing: 6) {
                            Button { Task { await toggleFav() } } label: { Image(systemName: isFav ? "heart.fill" : "heart").foregroundStyle(isFav ? Color(red: 1, green: 0.30, blue: 0.43) : T.text) }
                                .accessibilityIdentifier("card-fav").accessibilityLabel(isFav ? tr("Убрать из избранного") : tr("В избранное"))
                            Menu {
                                Button(reorder ? tr("Готово") : tr("Порядок")) { reorder.toggle() }.accessibilityIdentifier("card-reorder")
                                if c.own != true { Button { Task { await makeCopy() } } label: { Label(tr("Сделать свою версию"), systemImage: "doc.on.doc") }.accessibilityIdentifier("card-copy") }
                                if c.own == true { Button(role: .destructive) { askDelete = true } label: { Label(tr("Удалить тренировку"), systemImage: "trash") }.accessibilityIdentifier("card-delete") }
                            } label: { Image(systemName: "ellipsis.circle") }.accessibilityIdentifier("card-more").accessibilityLabel(tr("Ещё"))
                        }
                    }
                }
            }
            .sheet(item: $editing) { it in
                ItemEditor(item: it, onSave: { upd in
                    if let i = card?.main.firstIndex(where: { $0.id == upd.id }) { card?.main[i] = upd; dirty = true }
                }, onReplace: { replacing = it }, onRemove: { card?.main.removeAll { $0.id == it.id }; dirty = true })
                .presentationDetents([.large])
            }
            .sheet(item: $replacing) { old in
                CardExercisePicker { ex in
                    let t = ex.exerciseType == "TIME"
                    if let i = card?.main.firstIndex(where: { $0.id == old.id }) {
                        card?.main[i].exercise = .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType)
                        card?.main[i].reps = t ? nil : (ex.defaultReps ?? 10); card?.main[i].durationSec = t ? (ex.defaultDurationSec ?? 30) : nil
                        dirty = true
                    }
                }
            }
            .sheet(isPresented: $adding) {
                CardExercisePicker { ex in
                    let t = ex.exerciseType == "TIME"
                    let it = CardItem(id: "n-\(UUID().uuidString)", exercise: .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType),
                                      sets: ex.defaultSets ?? 1, reps: t ? nil : (ex.defaultReps ?? 10), durationSec: t ? (ex.defaultDurationSec ?? 30) : nil, restSec: 60)
                    card?.main.append(it); dirty = true
                }
            }
        }
        .task(id: tab) { if tab == 1, stats == nil { stats = try? await CardStats.load(id: target.id) } }
        .task { await load(); isFav = ((try? await API.shared.favoriteIDs("workouts")) ?? []).contains(target.id) }
        .confirmationDialog(tr("Удалить тренировку?"), isPresented: $askDelete, titleVisibility: .visible) {
            Button(tr("Удалить тренировку"), role: .destructive) { Task { await deleteIt() } }.accessibilityIdentifier("card-delete-ok")
            Button(tr("Отмена"), role: .cancel) {}
        }
        .alert(note, isPresented: Binding(get: { !note.isEmpty }, set: { if !$0 { note = "" } })) { Button("OK", role: .cancel) {} }
    }

    private var errorView: some View {
        VStack(spacing: 12) {
            Text(error).foregroundStyle(T.textSecondary).multilineTextAlignment(.center)
            Button(tr("Повторить")) { error = ""; Task { await load() } }
        }.padding()
    }

    /// Общий отдых, если у всех упражнений он одинаковый (последнее в круге не считаем), иначе nil.
    private func commonRest(_ c: CardData) -> Int? {
        let r = c.main.dropLast().map { $0.restSec ?? 0 }
        guard let f = r.first else { return c.main.first?.restSec ?? 0 }
        return r.allSatisfy { $0 == f } ? f : nil
    }

    private func setAllRest(_ delta: Int) {
        guard var c = card else { return }
        let base = commonRest(c) ?? 0
        let v = max(0, min(300, base + delta))
        for i in c.main.indices { c.main[i].restSec = v }
        card = c; dirty = true
    }

    private func content(_ c: CardData) -> some View {
        List {
            Section {
                Picker("", selection: $tab) { Text(tr("Упражнения")).tag(0); Text(tr("Аналитика")).tag(1) }
                    .pickerStyle(.segmented).accessibilityIdentifier("card-tab")
            }.listRowBackground(Color.clear)
            if tab == 1 { statsSections } else {
            heroSection(c)
            Section {
                Stepper(value: Binding(get: { card?.cycles ?? c.cycles }, set: { card?.cycles = $0; dirty = true }), in: 1...20) {
                    LabeledContent(tr("Круги"), value: "\(card?.cycles ?? c.cycles)")
                }.accessibilityIdentifier("card-cycles")
                HStack {
                    Text(tr("Отдых у всех"))
                    Spacer()
                    Button { setAllRest(-5) } label: { Image(systemName: "minus.circle.fill").font(.title3) }.buttonStyle(.plain).accessibilityIdentifier("card-rest-minus")
                    Text(commonRest(c).map { "\($0) \(tr("с"))" } ?? tr("разный"))
                        .monospacedDigit().frame(minWidth: 58).foregroundStyle(T.accent).accessibilityIdentifier("card-rest-value")
                    Button { setAllRest(5) } label: { Image(systemName: "plus.circle.fill").font(.title3) }.buttonStyle(.plain).accessibilityIdentifier("card-rest-plus")
                }
                if c.hasVersion {
                    HStack {
                        Label(tr("Твоя версия с прошлого раза"), systemImage: "bookmark.fill").foregroundStyle(T.accent).font(.footnote)
                        Spacer()
                        Button(tr("Вернуть оригинал")) { Task { await resetOriginal() } }.font(.footnote).accessibilityIdentifier("card-reset")
                    }
                }
            }.listRowBackground(T.surface)
            formatSection(c)
            phaseSection(tr("Разминка"), id: "warmup", binding: Binding(get: { card?.warmup ?? c.warmup }, set: { card?.warmup = $0 }))
            Section(tr("Основная часть")) {
                ForEach(c.main) { it in
                    Button { editing = it } label: {
                        HStack {
                            Text(it.exercise.nameRu).foregroundStyle(T.text)
                            Spacer()
                            Text(it.line).foregroundStyle(T.textSecondary).monospacedDigit()
                            Text("· \(it.restSec ?? 0) \(tr("с"))").font(.caption).foregroundStyle(T.textSecondary).monospacedDigit()
                        }
                    }.accessibilityIdentifier("card-item-\(it.exercise.id)")
                }
                .onDelete { idx in card?.main.remove(atOffsets: idx); dirty = true }
                .onMove { from, to in card?.main.move(fromOffsets: from, toOffset: to); dirty = true }
                Button { adding = true } label: { Label(tr("Добавить упражнение"), systemImage: "plus") }.accessibilityIdentifier("card-add")
            }.listRowBackground(T.surface)
            phaseSection(tr("Заминка"), id: "cooldown", binding: Binding(get: { card?.cooldown ?? c.cooldown }, set: { card?.cooldown = $0 }))
            if c.own == true { visibilitySection(c) }
            }
        }
        .environment(\.editMode, .constant(reorder ? .active : .inactive))
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("card-list")
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(T.heart).multilineTextAlignment(.center) }
                Button { Task { await start() } } label: {
                    Text(starting ? tr("Загрузка…") : tr("Начать тренировку")).font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent).tint(T.accent).disabled(starting || c.main.isEmpty)
                .accessibilityIdentifier("card-start")
            }
            .padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
        }
        // Отдельный экран начала, как «Настройка тренировки» в старом приложении.
    }

    /// Шапка: обложка, формат, длина, сложность, описание и ссылка на исходную тренировку («Переделано из …»).
    @ViewBuilder private func heroSection(_ c: CardData) -> some View {
        let hasHead = c.imageUrl != nil || c.description != nil || c.basedOn != nil || c.format != nil
        if hasHead {
            Section {
                if let u = c.imageUrl, !u.isEmpty {
                    AsyncImage(url: API.shared.mediaURL(u)) { $0.resizable().scaledToFill() } placeholder: { T.surface }
                        .frame(height: 150).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityIdentifier("card-cover")
                }
                HStack(spacing: 8) {
                    if let f = c.format, let t = ExLabels.formats[f] { badge(t.uppercased(), color: T.accent) }
                    if let m = c.durationMinutes, m > 0 { badge("\(m) " + tr("МИН"), color: T.textSecondary) }
                    if let d = c.difficulty { badge(tf("Уровень %@/5", d), color: T.textSecondary) }
                    badge("\(c.main.count) " + tr("УПР"), color: T.textSecondary)
                }.accessibilityElement(children: .combine).accessibilityIdentifier("card-badges")
                if let d = c.description, !d.isEmpty { Text(d).font(.footnote).foregroundStyle(T.textSecondary).accessibilityIdentifier("card-description") }
                if let b = c.basedOn {
                    Button { m.cardTarget = CardTarget(id: b.id, title: b.name) } label: {
                        Label(tf("Переделано из «%@»", b.name), systemImage: "arrow.2.squarepath").font(.footnote.weight(.semibold))
                    }.accessibilityIdentifier("card-based-on")
                }
            }.listRowBackground(T.surface)
        }
    }

    /// Формат — можно поменять под себя; выбор помнится для этой тренировки.
    private func formatSection(_ c: CardData) -> some View {
        Section {
            Picker(tr("Формат"), selection: Binding(
                get: { format.isEmpty ? (c.format ?? "CIRCUIT") : format },
                set: { v in
                    format = v == (c.format ?? "CIRCUIT") ? "" : v
                    UserDefaults.standard.set(format, forKey: "format.\(target.id)")
                })) {
                ForEach(["CIRCUIT", "SETS_REPS", "MAX_REPS", "FOR_TIME", "AMRAP", "EMOM", "TABATA"], id: \.self) { Text(ExLabels.formats[$0] ?? $0).tag($0) }
            }.accessibilityIdentifier("card-format")
        } footer: {
            switch format.isEmpty ? (c.format ?? "CIRCUIT") : format {
            case "CIRCUIT": Text(tr("Все упражнения по очереди, затем следующий круг."))
            case "SETS_REPS": Text(tr("Все подходы одного упражнения, затем следующее."))
            default: EmptyView()
            }
        }.listRowBackground(T.surface)
        .onAppear { format = UserDefaults.standard.string(forKey: "format.\(target.id)") ?? "" }
    }

    private func badge(_ t: String, color: Color) -> some View {
        Text(t).font(.system(size: 11, weight: .heavy)).tracking(0.6).foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 4).overlay(Capsule().stroke(color.opacity(0.6), lineWidth: 1))
    }

    private func dur(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

    @ViewBuilder private var statsSections: some View {
        if let st = stats {
            if !st.targetMuscles.isEmpty {
                Section(tr("Целевые мышцы")) {
                    MuscleMap(groups: st.targetMuscles, height: 200, color: Color(red: 1, green: 0.28, blue: 0.34)).frame(maxWidth: .infinity)
                    FlowLayout(spacing: 6) {
                        ForEach(st.targetMuscles, id: \.self) { m in
                            Text(ExLabels.muscle(m)).font(.system(size: 13, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 5)
                                .background(ExLabels.colors[m] ?? T.accent, in: Capsule())
                        }
                    }.accessibilityIdentifier("stats-muscles")
                }.listRowBackground(T.surface)
            }
            Section(tr("Интенсивность")) {
                HStack {
                    ProgressView(value: Double(st.difficulty) / 5).tint(T.accent)
                    Text("\(st.difficulty * 20)%").font(.headline.monospacedDigit()).accessibilityIdentifier("stats-intensity")
                }
            }.listRowBackground(T.surface)
            Section(tr("Рекорды")) {
                if st.timesCompleted > 0 {
                    LabeledContent(tr("Лучшее время"), value: st.bestDurationSec.map(dur) ?? "—").accessibilityIdentifier("stats-best")
                    LabeledContent(tr("Выполнено"), value: tf("%@ раз", st.timesCompleted)).accessibilityIdentifier("stats-times")
                    if let d = st.lastCompletedAt { LabeledContent(tr("Последний раз"), value: d.formatted(.dateTime.day().month(.wide).locale(AppLang.locale))) }
                } else {
                    Text(tr("Пока нет записей — сделайте тренировку, и здесь появятся рекорды.")).font(.footnote).foregroundStyle(T.textSecondary).accessibilityIdentifier("stats-empty")
                }
            }.listRowBackground(T.surface)
            if let c = st.comparison, !c.items.isEmpty {
                Section(tr("Сравнение с прошлым разом")) {
                    HStack {
                        Text(c.date.formatted(.dateTime.day().month().locale(AppLang.locale))).foregroundStyle(T.textSecondary)
                        Spacer()
                        Text(dur(c.durationSec)).monospacedDigit()
                        if let p = c.prevDurationSec {
                            let d = c.durationSec - p
                            Text("\(d < 0 ? "↓" : "↑")\(dur(abs(d)))").font(.footnote.weight(.bold)).foregroundStyle(d < 0 ? T.good : T.heart)
                        }
                    }
                    ForEach(c.items) { it in
                        HStack {
                            Text(it.name)
                            Spacer()
                            Text(it.isTime ? "\(it.value) \(tr("с"))" : "\(it.value)").monospacedDigit()
                            if let d = it.delta, d != 0 {
                                Text(d > 0 ? "+\(d)" : "\(d)").font(.footnote.weight(.bold)).foregroundStyle(d > 0 ? T.good : T.heart)
                            }
                        }
                    }
                    if c.hasPrev, let pct = c.progressPct {
                        LabeledContent(tr("Прогресс"), value: "\(pct >= 0 ? "+" : "")\(pct)%").foregroundStyle(pct >= 0 ? T.good : T.heart).accessibilityIdentifier("stats-progress")
                    }
                }.listRowBackground(T.surface)
            }
            if !st.history.isEmpty {
                Section(tr("История результатов")) {
                    ForEach(st.history) { run in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(run.date.formatted(.dateTime.day().month().year().locale(AppLang.locale))).font(.caption.weight(.bold)).foregroundStyle(T.textSecondary)
                            ForEach(Array(run.items.enumerated()), id: \.offset) { _, it in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(it.name).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(it.reps.map(String.init).joined(separator: " · ")).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(T.accent)
                                }
                            }
                        }.padding(.vertical, 2)
                    }
                }.listRowBackground(T.surface).accessibilityIdentifier("stats-history")
            }
        } else {
            Section { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    /// Кто видит свою тренировку (как «Кто видит эту тренировку» на странице старого приложения).
    @ViewBuilder private func visibilitySection(_ c: CardData) -> some View {
        let cur = card?.visibility ?? c.visibility ?? "PRIVATE"
        Section(tr("Кто видит эту тренировку")) {
            if cur == "CATALOG" {
                Text(tr("Стоит в общем каталоге рядом с готовыми тренировками.")).font(.footnote).foregroundStyle(T.textSecondary)
            } else {
                Picker("", selection: Binding(get: { cur }, set: { setVisibility($0) })) {
                    Text(tr("Только я")).tag("PRIVATE"); Text(tr("Открыта всем")).tag("PUBLIC")
                }.pickerStyle(.segmented).accessibilityIdentifier("card-visibility")
                Text(cur == "PUBLIC" ? tr("Появилась в разделе «Тренировки пользователей».") : tr("Никто, кроме тебя, её не видит."))
                    .font(.footnote).foregroundStyle(T.textSecondary).accessibilityIdentifier("card-visibility-hint")
            }
            if !visError.isEmpty { Text(visError).font(.footnote).foregroundStyle(T.heart) }
        }.listRowBackground(T.surface)
    }

    private func setVisibility(_ v: String) {
        let prev = card?.visibility
        card?.visibility = v; visError = ""
        Task {
            do { try await API.shared.setVisibility(workoutId: target.id, v) }
            catch { card?.visibility = prev; visError = errorText(error) }
        }
    }

    @ViewBuilder private func phaseSection(_ title: String, id: String, binding: Binding<CardPhase>) -> some View {
        let p = binding.wrappedValue
        Section(title) {
            if p.options.isEmpty {
                Text(tr("Нет наборов")).foregroundStyle(T.textSecondary)
            } else {
                Toggle(tr("Включить"), isOn: binding.include).tint(T.accent).accessibilityIdentifier("card-\(id)-toggle")
                if p.include {
                    Picker(tr("Набор"), selection: binding.selected) {
                        ForEach(p.options) { o in Text("\(o.name) · \(o.totalSec / 60 > 0 ? "\(o.totalSec / 60) \(tr("мин"))" : "\(o.totalSec) \(tr("с"))")").tag(Optional(o.id)) }
                    }
                    .pickerStyle(.navigationLink).accessibilityIdentifier("card-\(id)-picker")
                    // Как в старом приложении: выбранный набор становится набором по умолчанию для всех тренировок.
                    if let sel = p.selected {
                        if madeDefault[id] == sel {
                            Label(tr("Набор по умолчанию"), systemImage: "checkmark").foregroundStyle(T.textSecondary).accessibilityIdentifier("card-\(id)-is-default")
                        } else {
                            Button { Task { await makeDefault(id, sel) } } label: { Label(tr("По умолчанию"), systemImage: "star") }
                                .accessibilityIdentifier("card-\(id)-default")
                        }
                    }
                }
            }
        }.listRowBackground(T.surface)
    }

    private func makeDefault(_ kind: String, _ routineId: String) async {
        do {
            _ = try await API.shared.send("PUT", "v1/routines/default", body: try JSONSerialization.data(withJSONObject: ["type": kind, "routineId": routineId]))
            madeDefault[kind] = routineId
        } catch { note = errorText(error) }
    }

    private func load() async {
        do { card = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: target.id)); dirty = false }
        catch { self.error = error.localizedDescription }
    }

    private func toggleFav() async {
        let was = isFav; isFav.toggle()
        do { isFav = try await API.shared.toggleFavorite("workouts", id: target.id) } catch { isFav = was; self.error = errorText(error) }
    }
    private func makeCopy() async {
        do { try await API.shared.copyWorkout(id: target.id); note = tr("Копия создана: она в «Мои» и в списке тренировок.") }
        catch { note = errorText(error) }
    }
    private func deleteIt() async {
        do { try await API.shared.deleteWorkout(id: target.id); dismiss() }
        catch { note = errorText(error) }
    }

    private func resetOriginal() async {
        do { try await API.shared.resetVersion(id: target.id); await load() }
        catch { self.error = error.localizedDescription }
    }

    private func start() async {
        guard let c = card else { return }
        starting = true; defer { starting = false }
        m.wakeWatch()
        func pick(_ p: CardPhase) -> String { (!p.include || p.selected == nil) ? "none" : p.selected! }
        do {
            var unsaved = false
            if dirty {
                do { try await API.shared.saveVersion(id: target.id, card: c); dirty = false }
                catch is URLError { unsaved = true }   // без сети: правки действуют на это занятие
            }
            var d: Data
            if unsaved {
                guard let local = OfflineStore.plan(workout: target.id, warmup: pick(c.warmup), cooldown: pick(c.cooldown), card: c.editJSON) else { throw OfflineStore.NotSaved() }
                d = local
            } else {
                d = try await API.shared.startPlanData(id: target.id, warmup: pick(c.warmup), cooldown: pick(c.cooldown))
            }
            d = reformatPlan(d, to: UserDefaults.standard.string(forKey: "format.\(target.id)") ?? "")
            try m.launch(d, title: target.title) { await start() }
        } catch { self.error = error.localizedDescription }
    }
}

extension CardData {
    /// Круги и основная часть с правками — тем же видом, что в плане.
    var editJSON: Data? {
        let items: [[String: Any]] = main.map { it in
            var ex: [String: Any] = ["id": it.exercise.id, "nameRu": it.exercise.nameRu]
            if let v = it.exercise.nameEn { ex["nameEn"] = v }
            if let v = it.exercise.exerciseType { ex["exerciseType"] = v }
            var d: [String: Any] = ["id": it.id, "exercise": ex, "sets": it.sets ?? 1, "restSec": it.restSec ?? 0, "restFixed": true]
            if it.isTime { d["durationSec"] = it.durationSec ?? 30 } else { d["reps"] = it.reps ?? 10 }
            return d
        }
        return try? JSONSerialization.data(withJSONObject: ["cycles": cycles, "main": items])
    }
}

/// Правка одного упражнения: подходы, повторы или секунды, отдых.
private struct ItemEditor: View {
    @State var item: CardItem
    let onSave: (CardItem) -> Void
    var onReplace: (() -> Void)?
    var onRemove: (() -> Void)?

    var body: some View {
        ExerciseEditSheet(
            exerciseId: item.exercise.id, name: item.exercise.nameRu, isTime: item.isTime,
            sets: Binding(get: { item.sets ?? 1 }, set: { item.sets = $0 }),
            value: Binding(get: { item.isTime ? (item.durationSec ?? 30) : (item.reps ?? 10) }, set: { if item.isTime { item.durationSec = $0 } else { item.reps = $0 } }),
            rest: Binding(get: { item.restSec ?? 0 }, set: { item.restSec = $0 }),
            onReplace: onReplace, onRemove: onRemove, onDone: { onSave(item) })
    }
}

/// Выбор упражнения для добавления в тренировку (с поиском).
private struct CardExercisePicker: View {
    let onPick: (ExerciseRow) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var all: [ExerciseRow] = []
    @State private var q = ""
    @State private var place: PlaceFilter?
    @AppStorage(PlaceFilter.key) private var onlyPlace = false

    private var shown: [ExerciseRow] {
        all.filter { (q.isEmpty || $0.nameRu.localizedCaseInsensitiveContains(q)) && (!onlyPlace || place?.allows($0) != false) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let place { Toggle(place.title, isOn: $onlyPlace).tint(T.accent).accessibilityIdentifier("pick-place") }
                ForEach(shown) { ex in
                    Button { onPick(ex); dismiss() } label: {
                        HStack { Text(ex.nameRu).foregroundStyle(T.text); Spacer(); Text(ex.category).font(.caption).foregroundStyle(T.textSecondary) }
                    }
                }
            }
            .searchable(text: $q).navigationTitle(tr("Добавить упражнение")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Закрыть")) { dismiss() } } }
            .task { all = (try? await API.shared.exercises()) ?? []; place = await PlaceFilter.active() }
        }
    }
}
