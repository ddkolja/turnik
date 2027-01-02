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
struct CardItem: Codable, Identifiable, Equatable {
    struct Ex: Codable, Equatable { let id: String; let nameRu: String; let nameEn: String?; let exerciseType: String?; var defaultReps: Int? = nil }
    var id: String
    var exercise: Ex
    var sets: Int?
    var reps: Int?
    var durationSec: Int?
    var restSec: Int?
    var weightKg: Double?
    var amrap: Bool?
    var targetReps: Int?
    /// Номер круга, если круги состоят из разных упражнений.
    var roundNo: Int?

    /// Сколько повторов выйдет всего.
    func total(cycles: Int) -> Int { max(sets ?? 1, 1) * max(cycles, 1) * (reps ?? 10) }
    var isTime: Bool { exercise.exerciseType == "TIME" || ((durationSec ?? 0) > 0 && (reps ?? 0) == 0) }
    /// Строка сама по себе «сколько сможешь»: числа в плане нет.
    var isOpen: Bool { !isTime && (amrap == true || (reps ?? 0) == 0) }
    var line: String { line(toMax: false) }
    func line(toMax: Bool) -> String {
        let s = max(sets ?? 1, 1)
        if !toMax, let t = targetReps, t > 0 { return tf("всего %@", t) }
        if toMax || isOpen { return s > 1 ? "\(s) × \(tr("макс"))" : tr("макс") }
        let v = isTime ? "\(durationSec ?? 0) \(tr("с"))" : "\(reps ?? 0)"
        return s > 1 ? "\(s) × \(v)" : (isTime ? v : "× \(v)")
    }
}

/// Строка списка на карточке: упражнение или лесенка (одно упражнение несколько раз подряд).
enum CardLine: Identifiable {
    case one(CardItem), ladder([CardItem], open: Bool)
    var id: String { switch self { case .one(let i): i.id; case .ladder(let r, _): "ladder-\(r[0].id)" } }
    var items: [CardItem] { switch self { case .one(let i): [i]; case .ladder(let r, _): r } }
    var ids: Set<String> { Set(items.map(\.id)) }

    static func list(_ main: [CardItem], open: Set<String>, flat: Bool, format: String? = nil) -> [CardLine] {
        // Формат «Лесенка»: упражнение со всеми ступенями — одна строка, и переставляется она целиком.
        if format == "LADDER" { return consecutiveRuns(main) { $0.exercise.id }.map { .ladder($0, open: false) } }
        if flat { return main.map { .one($0) } }
        return consecutiveRuns(main) { "\($0.exercise.id)-\($0.roundNo ?? 0)" }.flatMap { r -> [CardLine] in
            guard r.count > 1 else { return [.one(r[0])] }
            let isOpen = open.contains(r[0].id)
            return [.ladder(r, open: isOpen)] + (isOpen ? r.map { .one($0) } : [])
        }
    }
    /// «2, 3, 4, 3, 2»; несколько подходов — «5 × 10».
    static func steps(_ r: [CardItem], toMax: Bool = false) -> String {
        r.map { i in
            let n = max(i.sets ?? 1, 1), v = toMax || i.isOpen ? tr("макс") : i.isTime ? "\(i.durationSec ?? 0) \(tr("с"))" : "\(i.reps ?? 0)"
            return n > 1 ? "\(n) × \(v)" : v
        }.joined(separator: ", ")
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
    var cycleRestSec: Int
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
    var toMax: Bool?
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
    @State private var typing = false        // открыта клавиатура: её «Готово» ложится поверх «Начать»
    /// Правки, которые ещё не подтвердил сервер; лежат и на диске (`CardDrafts`).
    @State private var draft = CardDraft()
    @State private var saving: Task<Void, Never>?
    @State private var saveNote = SaveNote.none
    @State private var askReset = false
    @State private var before: CardData?      // какой карточка была до первой правки в этом окне
    private enum SaveNote: Equatable { case none, saving, saved, waiting, failed(String) }
    @State private var editing: CardItem?
    @State private var replacing: CardItem?
    private struct LadderTarget: Identifiable { let items: [CardItem]; var id: String { items[0].id } }
    @State private var ladder: LadderTarget?
    @State private var adding = false
    @State private var reorder = false
    @State private var openLadders: Set<String> = []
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
                                Button { Task { await makeCopy() } } label: { Label(tr("Сделать копию"), systemImage: "doc.on.doc") }.accessibilityIdentifier("card-copy")
                                if c.own == true { Button(role: .destructive) { askDelete = true } label: { Label(tr("Удалить тренировку"), systemImage: "trash") }.accessibilityIdentifier("card-delete") }
                            } label: { Image(systemName: "ellipsis.circle") }.accessibilityIdentifier("card-more").accessibilityLabel(tr("Ещё"))
                        }
                    }
                }
            }
            .sheet(item: $editing) { it in
                ItemEditor(item: it, toMax: card?.isMax ?? false, showsSets: card.map(bySets) ?? false, isSum: card?.format == "VOLUME", onSave: { upd in
                    change(.main) { c in if let i = c.main.firstIndex(where: { $0.id == upd.id }) { c.main[i] = upd } }
                }, onReplace: { replacing = it }, onRemove: { change(.main) { c in c.main.removeAll { $0.id == it.id }; c.settle() } })
                .presentationDetents([.large])
            }
            .sheet(item: $ladder) { ladderSheet($0) }
            .sheet(item: $replacing) { old in
                ExercisePicker(similarTo: old.exercise.id) { ex in
                    let t = ex.exerciseType == "TIME"
                    change(.main) { c in
                        if c.format == "LADDER" { c.replaceLadder(old.id, with: ex); return }
                        guard let i = c.main.firstIndex(where: { $0.id == old.id }) else { return }
                        c.main[i].exercise = .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType)
                        c.main[i].reps = t ? nil : c.format == "VOLUME" ? c.main[i].reps ?? 100 : (ex.defaultReps ?? 10); c.main[i].durationSec = t ? (ex.defaultDurationSec ?? 30) : nil
                        c.main[i].weightKg = nil; c.main[i].amrap = nil; c.main[i].targetReps = nil
                    }
                }
            }
            .sheet(isPresented: $adding) {
                ExercisePicker { ex in
                    let t = ex.exerciseType == "TIME"
                    let it = CardItem(id: "n-\(UUID().uuidString)", exercise: .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType),
                                      sets: card.map(bySets) == true ? ex.defaultSets ?? 1 : 1, reps: t ? nil : card?.format == "VOLUME" ? 100 : (ex.defaultReps ?? 10), durationSec: t ? (ex.defaultDurationSec ?? 30) : nil, restSec: 60)
                    change(.main) { c in var it = it; it.roundNo = c.main.last?.roundNo; c.main.append(it) }
                    if card?.format == "LADDER" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { ladder = LadderTarget(items: [it]) } }
                }
            }
        }
        .task(id: tab) { if tab == 1, stats == nil { stats = try? await CardStats.load(id: target.id) } }
        .task { await load(); isFav = ((try? await API.shared.favoriteIDs("workouts")) ?? []).contains(target.id) }
        .onDisappear { if case .none = saveNote {} else { saving?.cancel(); let id = target.id; Task { await Self.push(id) } } }
        .confirmationDialog(tr("Вернуть тренировку как была?"), isPresented: $askReset, titleVisibility: .visible) {
            Button(tr("Вернуть оригинал"), role: .destructive) { Task { await resetOriginal() } }.accessibilityIdentifier("card-reset-ok")
            Button(tr("Отмена"), role: .cancel) {}
        } message: { Text(tr("Все ваши правки этой тренировки пропадут: упражнения, порядок, числа, отдых и вид.")) }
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

    /// Выбранный набор запоминается, а убирают разминку и заминку только на этот раз (владелец, 31.12.2026).
    private func setPhase(_ v: CardPhase, _ key: WritableKeyPath<CardData, CardPhase>, _ part: Part) {
        if v.selected != card?[keyPath: key].selected { change(part) { $0[keyPath: key] = v } } else { card?[keyPath: key] = v }
    }

    private func setAllRest(_ v: Int) { change(.main) { c in for i in c.main.indices { c.main[i].restSec = v } } }

    // MARK: сохранение — каждая правка сразу

    private enum Part { case main, cycleRest, format, warmup, cooldown }

    private func change(_ parts: Part..., f: (inout CardData) -> Void) {
        guard var c = card else { return }
        if before == nil { before = c }
        f(&c); c.hasVersion = true; card = c
        for p in parts {
            switch p {
            case .main: draft.main = c.main; draft.cycles = c.cycles
            case .cycleRest: draft.cycleRestSec = c.cycleRestSec
            case .format: draft.format = c.format; draft.toMax = c.toMax
            case .warmup: draft.warmup = .init(include: true, selected: c.warmup.selected)
            case .cooldown: draft.cooldown = .init(include: true, selected: c.cooldown.selected)
            }
        }
        CardDrafts.write(target.id, draft)
        saveNote = .saving
        saving?.cancel()
        // Несколько нажатий «+» подряд уходят одним запросом.
        saving = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { await saveNow() } }
    }

    /// «Отменить правки»: как было при открытии карточки.
    private func undo() {
        guard let b = before else { return }
        if !b.hasVersion { Task { await resetOriginal(); if card?.hasVersion == false { before = nil } }; return }   // без сети кнопка остаётся
        change(.main, .cycleRest, .format, .warmup, .cooldown) { $0 = b }
        before = nil
    }

    private func saveNow() async {
        switch await Self.push(target.id) {
        case .saved: if let left = CardDrafts.read(target.id) { draft = left } else { draft = CardDraft(); if saveNote != .none { saveNote = .saved } }
        case .waiting: saveNote = .waiting
        case .rejected(let why): saveNote = .failed(why)
        }
    }

    @discardableResult private static func push(_ id: String) async -> CardDrafts.Outcome {
        let r = await CardDrafts.send(id)
        if case .saved = r { NotificationCenter.default.post(name: .turnikVersionSaved, object: nil) }
        return r
    }

    @ViewBuilder private var saveRow: some View {
        switch saveNote {
        case .none: EmptyView()
        case .saving: Label(tr("Сохраняю…"), systemImage: "arrow.triangle.2.circlepath").font(.footnote).foregroundStyle(T.textSecondary).accessibilityIdentifier("card-save-state")
        case .saved: Label(tr("Сохранено"), systemImage: "checkmark").font(.footnote).foregroundStyle(T.goodText).accessibilityIdentifier("card-save-state")
        case .waiting: Label(tr("Сохранено на телефоне. Отправится, когда появится сеть"), systemImage: "wifi.slash").font(.footnote).foregroundStyle(T.textSecondary).accessibilityIdentifier("card-save-state")
        case .failed(let why):
            HStack {
                Text(tf("Не сохранено: %@", why)).font(.footnote).foregroundStyle(T.heart).accessibilityIdentifier("card-save-state")
                Spacer()
                Button(tr("Повторить")) { saveNote = .saving; Task { await saveNow() } }.font(.footnote).buttonStyle(.borderless).accessibilityIdentifier("card-save-retry")
            }
        }
    }

    private func content(_ c: CardData) -> some View {
        List {
            Section {
                Picker("", selection: $tab) { Text(tr("Упражнения")).tag(0); Text(tr("Аналитика")).tag(1) }
                    .pickerStyle(.segmented).accessibilityIdentifier("card-tab")
            }.listRowBackground(Color.clear)
            if tab == 1 { statsSections } else {
            // Круги — сверху: ответ владельца, число кругов видно первым делом при изменении тренировки.
            if !oneRun(c), !bySets(c) {
                Section {
                    Stepper(value: Binding(get: { card?.cycles ?? c.cycles }, set: { v in change(.main) { $0.setCycles(v) } }), in: 1...100) {
                        LabeledContent(tr("Круги"), value: "\(card?.cycles ?? c.cycles)")
                    }.accessibilityIdentifier("card-cycles")
                }.listRowBackground(T.surface)
            }
            heroSection(c)
            formatSection(c)
            Section {
                if c.format != "VOLUME" {
                SecondsField(title: commonRest(c) == nil ? tr("Отдых у всех (сейчас разный)") : tr("Отдых у всех"),
                             value: Binding(get: { card.flatMap(commonRest) ?? 0 }, set: { setAllRest($0) }), live: true, id: "card-rest")
                }
                if !oneRun(c), !bySets(c), c.cycles > 1 {
                    SecondsField(title: tr("Отдых между кругами"), value: Binding(get: { card?.cycleRestSec ?? c.cycleRestSec }, set: { v in change(.cycleRest) { $0.cycleRestSec = v } }), live: true, id: "card-cycle-rest")
                }
                if c.hasVersion {
                    HStack {
                        Label(tr("Твоя версия"), systemImage: "bookmark.fill").foregroundStyle(T.accentText).font(.footnote)
                        Spacer()
                        if before != nil { Button(tr("Отменить правки")) { undo() }.font(.footnote).buttonStyle(.borderless).padding(.trailing, 8).accessibilityIdentifier("card-undo") }
                        Button(tr("Вернуть оригинал")) { askReset = true }.font(.footnote).buttonStyle(.borderless).accessibilityIdentifier("card-reset")
                    }
                }
            }.listRowBackground(T.surface)
            phaseSection(tr("Разминка"), id: "warmup", binding: Binding(get: { card?.warmup ?? c.warmup }, set: { v in setPhase(v, \.warmup, .warmup) }))
            Section {
                let lines = CardLine.list(c.main, open: openLadders, flat: reorder, format: c.format)
                ForEach(lines) { l in
                    switch l {
                    case .ladder(let r, let open):
                    Button { if c.format == "LADDER" { ladder = LadderTarget(items: r); return }; withAnimation { if open { openLadders.remove(r[0].id) } else { openLadders.insert(r[0].id) } } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(r[0].exercise.nameRu).foregroundStyle(T.text)
                                Spacer()
                                if !c.isMax, !r.contains(where: { $0.isTime || $0.isOpen }) { Text(tf("всего %@", r.reduce(0) { $0 + $1.total(cycles: c.cycles) })).foregroundStyle(T.textSecondary).monospacedDigit() }
                                Image(systemName: c.format == "LADDER" ? "chevron.right" : open ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(T.textSecondary)
                            }
                            Text(CardLine.steps(r, toMax: c.isMax)).font(.subheadline).foregroundStyle(T.textSecondary).monospacedDigit()
                        }
                    }.accessibilityIdentifier("card-ladder-\(r[0].exercise.id)")
                    case .one(let it):
                    Button { editing = it } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            if let r = c.roundStart(it) { Text(tf("Круг %@", r)).font(.caption.weight(.heavy)).foregroundStyle(T.accentText).accessibilityIdentifier("card-round-\(r)") }
                            HStack {
                                Text(it.exercise.nameRu).foregroundStyle(T.text)
                                Spacer()
                                Text(c.format == "VOLUME" && !it.isTime ? tf("всего %@", it.reps ?? 0) : it.line(toMax: c.isMax)).foregroundStyle(T.textSecondary).monospacedDigit()
                                // После последнего упражнения круга — отдых между кругами, он выше.
                                if c.format != "VOLUME", bySets(c) || !c.endsRound(it) { Text("· \(it.restSec ?? 0) \(tr("с"))").font(.caption).foregroundStyle(T.textSecondary).monospacedDigit() }
                            }
                        }
                    }.accessibilityIdentifier("card-item-\(it.exercise.id)")
                    }
                }
                .onDelete { idx in let gone = idx.reduce(into: Set<String>()) { $0.formUnion(lines[$1].ids) }; change(.main) { c in c.main.removeAll { gone.contains($0.id) }; c.settle() } }
                // Перестановка — по отдельным строкам: лесенки раскрываются кнопкой «Порядок».
                .onMove(perform: c.format == "LADDER" ? { from, to in change(.main) { var l = lines; l.move(fromOffsets: from, toOffset: to); $0.main = l.flatMap(\.items) } } : lines.count == c.main.count && !lines.contains { if case .ladder = $0 { true } else { false } }
                        ? { from, to in change(.main) { $0.main.move(fromOffsets: from, toOffset: to); $0.settle() } } : nil)
                Button { adding = true } label: { Label(tr("Добавить упражнение"), systemImage: "plus") }.accessibilityIdentifier("card-add")
            } header: {
                HStack {
                    Text(tr("Основная часть"))
                    Spacer()
                    if c.main.count > 1 {
                        Button { withAnimation { reorder.toggle() } } label: { Text(reorder ? tr("Готово") : tr("Порядок")).frame(minWidth: 64, minHeight: 44, alignment: .trailing).contentShape(Rectangle()) }
                            .font(.footnote.weight(.semibold)).textCase(nil).accessibilityIdentifier("card-reorder")
                    }
                }
            }.listRowBackground(T.surface)
            phaseSection(tr("Заминка"), id: "cooldown", binding: Binding(get: { card?.cooldown ?? c.cooldown }, set: { v in setPhase(v, \.cooldown, .cooldown) }))
            if c.own == true { visibilitySection(c) }
            }
        }
        .environment(\.editMode, .constant(reorder ? .active : .inactive))
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("card-list")
        .scrollDismissesKeyboard(.immediately)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        .safeAreaInset(edge: .bottom) {
            if !typing { VStack(spacing: 6) {
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(T.heart).multilineTextAlignment(.center) }
                saveRow   // у кнопки, а не в списке: видно, где бы список ни стоял
                Button { Task { await start() } } label: {
                    Text(starting ? tr("Загрузка…") : tr("Начать тренировку")).font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent).tint(T.accent).disabled(starting || c.main.isEmpty)
                .accessibilityIdentifier("card-start")
            }
            .padding(.horizontal, 16).padding(.vertical, 10).background(.bar) }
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
                    if let t = ExLabels.formats[c.shape] { badge(t.uppercased(), color: T.accentText) }
                    if c.isMax { badge(tr("На максимум").uppercased(), color: T.accentText) }
                    if let m = c.durationMinutes, m > 0 { badge("\(m) " + tr("МИН"), color: T.textSecondary) }
                    if let d = c.difficulty { badge(tf("Уровень %@/5", d), color: T.textSecondary) }
                    badge("\(Set(c.main.map(\.exercise.id)).count) " + tr("УПР"), color: T.textSecondary)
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

    private func ladderSheet(_ t: LadderTarget) -> some View {
        let first = t.items[0], ids = t.items.map(\.id)
        let others = (card?.main.count ?? 0) - t.items.count   // сервер хранит до 60 строк
        return LadderSheet(name: first.exercise.nameRu, isTime: first.isTime, start: t.items.map { $0.isTime ? $0.durationSec ?? 30 : $0.reps ?? 10 },
                           startRest: first.restSec ?? 60, limit: 60 - others,
                           onSave: { n, rest in change(.main) { $0.setLadder(ids, reps: n, rest: rest) } },
                           onReplace: { replacing = card?.main.first { ids.contains($0.id) } },
                           onRemove: { change(.main) { $0.main.removeAll { ids.contains($0.id) } } })
    }

    /// Лесенка и «Сумма» проходятся один раз, кругов у них нет.
    private func oneRun(_ c: CardData) -> Bool { c.format == "LADDER" || c.format == "VOLUME" }
    private func bySets(_ c: CardData) -> Bool { c.format == "SETS_REPS" }

    /// Формат стоит как задуман (владелец, 31.12.2026); здесь только «на максимум» и пояснение.
    private func formatSection(_ c: CardData) -> some View {
        Section {
            if c.canMax {
                Toggle(tr("На максимум"), isOn: Binding(get: { (card ?? c).isMax }, set: { v in change(.format, .main) { $0.setMax(v) } }))
                    .tint(T.accent).accessibilityIdentifier("card-to-max")
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                switch c.shape {
                case "CIRCUIT": Text(tr("Все упражнения по очереди, затем следующий круг."))
                case "SETS_REPS": Text(tr("Все подходы одного упражнения с отдыхом, затем следующее."))
                case "LADDER": Text(tr("Вся лесенка первого упражнения, потом вся лесенка следующего. Сделал меньше — после отдыха добираешь остаток."))
                case "VOLUME": Text(tr("Вбиваешь каждый подход, остаток уменьшается. Отдыхаешь сколько нужно. Упражнения можно чередовать в любой момент."))
                default: EmptyView()
                }
                if c.isMax { Text(tr("Чисел нет: делаешь сколько сможешь и вписываешь после подхода. Планка идёт секундомером, пока не остановишь.")) }
            }
        }.listRowBackground(T.surface)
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
                                    Text(it.reps.map(String.init).joined(separator: " · ")).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(T.accentText)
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
        // Правки прошлого раза могли не дойти: сперва отправить, потом читать.
        if let left = CardDrafts.read(target.id) { draft = left; saveNote = .saving; await saveNow() }
        do {
            var c = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: target.id))
            if let left = CardDrafts.read(target.id) { draft = left; left.apply(to: &c) }
            card = c
        } catch { self.error = loadText(error) }
    }

    private func toggleFav() async {
        let was = isFav; isFav.toggle()
        do { isFav = try await API.shared.toggleFavorite("workouts", id: target.id) } catch { isFav = was; self.error = errorText(error) }
    }
    /// Копия — то, что сейчас на карточке, со всеми правками; сразу открывается.
    private func makeCopy() async {
        guard let c = card else { return }
        do {
            let id = try await CardDrafts.copy(target.id, card: c)
            NotificationCenter.default.post(name: .turnikVersionSaved, object: nil)
            m.cardTarget = CardTarget(id: id, title: c.name + tr(" (копия)"))
        } catch { note = errorText(error) }
    }
    private func deleteIt() async {
        do { try await API.shared.deleteWorkout(id: target.id); dismiss() }
        catch { note = errorText(error) }
    }

    private func resetOriginal() async {
        saving?.cancel()
        do {
            try await API.shared.resetVersion(id: target.id)
            CardDrafts.drop(target.id); draft = CardDraft(); saveNote = .none; before = nil
            NotificationCenter.default.post(name: .turnikVersionSaved, object: nil)
            await load()
        } catch { note = errorText(error) }
    }

    private func start() async {
        guard let c = card else { return }
        starting = true; defer { starting = false }
        m.wakeWatch()
        func pick(_ p: CardPhase) -> String { p.include ? p.selected ?? "none" : "none" }
        let warm = pick(c.warmup), cool = pick(c.cooldown)
        do {
            saving?.cancel()
            if CardDrafts.read(target.id) != nil { saveNote = .saving; await saveNow() }
            let d: Data
            if CardDrafts.read(target.id) != nil {   // правки не дошли: занимаемся по тому, что на карточке
                guard let local = OfflineStore.plan(workout: target.id, warmup: warm, cooldown: cool, card: c.editJSON) else { throw OfflineStore.NotSaved() }
                d = local
            } else {
                d = try await API.shared.startPlanData(id: target.id, warmup: warm, cooldown: cool, card: c.editJSON)
            }
            try m.launch(d, title: target.title) { await start() }
        } catch { self.error = loadText(error) }
    }
}

extension CardData {
    /// Порядок упражнений: MAX_REPS из каталога — это круговая, «на максимум» — признак поверх неё.
    var shape: String { format == nil || format == "MAX_REPS" || format == "FOR_TIME" ? "CIRCUIT" : format! }
    var canMax: Bool { shape == "CIRCUIT" || shape == "SETS_REPS" }
    var isMax: Bool { canMax && (toMax ?? (format == "MAX_REPS")) }

    /// Ступени лесенки на месте этих строк: упражнение и вес прежние, отдых у всех один.
    mutating func setLadder(_ ids: [String], reps: [Int], rest: Int) {
        guard let at = main.firstIndex(where: { ids.contains($0.id) }), !reps.isEmpty else { return }
        let first = main[at]
        main.removeAll { ids.contains($0.id) }
        main.insert(contentsOf: reps.enumerated().map { n, r in
            var x = first
            if n > 0 { x.id = "n-\(UUID().uuidString)" }
            x.sets = 1; if x.isTime { x.durationSec = r } else { x.reps = r }; x.restSec = rest; x.amrap = nil; x.targetReps = nil
            return x
        }, at: at)
    }

    /// Другое упражнение на тех же ступенях. Повторы сменились на секунды — ступени строят заново.
    mutating func replaceLadder(_ id: String, with ex: ExerciseRow) {
        guard let run = consecutiveRuns(main, by: { $0.exercise.id }).first(where: { $0.contains { $0.id == id } }) else { return }
        let t = ex.exerciseType == "TIME", ids = Set(run.map(\.id))
        for i in main.indices where ids.contains(main[i].id) {
            let n = main[i].isTime ? main[i].durationSec : main[i].reps
            main[i].exercise = .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType)
            main[i].reps = t ? nil : n; main[i].durationSec = t ? n : nil
            main[i].weightKg = nil; main[i].amrap = nil; main[i].targetReps = nil
        }
    }

    /// Числа остаются в строках: выключил — всё как было. Если чисел не было ни у одной, ставятся обычные для упражнения.
    mutating func setMax(_ on: Bool) {
        format = shape; toMax = on
        guard !on else { return }
        let reps = main.indices.filter { !main[$0].isTime && main[$0].targetReps == nil }
        guard !reps.isEmpty, reps.allSatisfy({ main[$0].isOpen }) else { return }
        for i in reps { main[i].amrap = nil; main[i].reps = max(1, main[i].exercise.defaultReps ?? 10) }
    }

    /// Номер круга, если с этой строки он начинается (только у кругов из разных упражнений).
    func roundStart(_ it: CardItem) -> Int? {
        guard format != "SETS_REPS", let r = it.roundNo, main.first(where: { $0.roundNo == r })?.id == it.id else { return nil }
        return r
    }
    func endsRound(_ it: CardItem) -> Bool { it.id == main.last?.id || (it.roundNo != nil && main.last { $0.roundNo == it.roundNo }?.id == it.id) }

    /// После перестановки и удаления строк круги пересчитываются.
    mutating func settle() {
        guard main.contains(where: { $0.roundNo != nil }) else { return }
        let r = settleRounds(main.map(\.roundNo))
        for i in main.indices { main[i].roundNo = r[i] }
        cycles = r.compactMap { $0 }.max() ?? 1
    }

    /// Кругов больше — повторяется последний, меньше — последние убираются.
    mutating func setCycles(_ v: Int) {
        guard let last = main.compactMap(\.roundNo).max() else { cycles = v; return }
        let tail = main.filter { $0.roundNo == last }
        if v > last {
            for r in (last + 1)...v { main += tail.map { var x = $0; x.id = "n-\(UUID().uuidString)"; x.roundNo = r; return x } }
            cycles = v
        } else { main.removeAll { $0.roundNo! > v }; settle(); if v == 1 { cycles = 1 } }
    }

    /// Круги, вид, отдых и основная часть с правками — тем же видом, что в плане.
    var editJSON: Data? {
        let sets = format == "SETS_REPS"
        let items: [[String: Any]] = main.enumerated().map { n, it in
            var ex: [String: Any] = ["id": it.exercise.id, "nameRu": it.exercise.nameRu]
            if let v = it.exercise.nameEn { ex["nameEn"] = v }
            if let v = it.exercise.exerciseType { ex["exerciseType"] = v }
            // Отдых после последнего упражнения круга — это отдых между кругами.
            var d: [String: Any] = ["id": it.id, "exercise": ex, "sets": it.sets ?? 1, "restSec": it.restSec ?? 0, "restFixed": n < main.count - 1]
            if let v = it.roundNo, !sets { d["roundNo"] = v }
            if it.isTime { d["durationSec"] = it.durationSec ?? 30 } else if let r = it.reps { d["reps"] = r }
            if let v = it.targetReps { d["targetReps"] = v }
            if let v = it.weightKg { d["weightKg"] = v }
            if let v = it.amrap { d["amrap"] = v }
            return d
        }
        return try? JSONSerialization.data(withJSONObject: ["cycles": cycles, "main": items, "format": shape, "toMax": isMax, "cycleRestSec": cycleRestSec, "cycleRestExact": true])
    }
}

extension Notification.Name {
    /// Своя версия тренировки изменилась: список показывает её вид и круги.
    static let turnikVersionSaved = Notification.Name("turnik.versionSaved")
}

/// Правка одного упражнения: подходы, повторы или секунды, отдых.
/// Каждое изменение сохраняется сразу, закрыть окно можно как угодно.
private struct ItemEditor: View {
    @State var item: CardItem
    var toMax = false
    var showsSets = true
    var isSum = false
    let onSave: (CardItem) -> Void
    var onReplace: (() -> Void)?
    var onRemove: (() -> Void)?

    private func set(_ f: (inout CardItem) -> Void) { var n = item; f(&n); item = n; onSave(n) }

    var body: some View {
        ExerciseEditSheet(
            exerciseId: item.exercise.id, name: item.exercise.nameRu, isTime: item.isTime,
            sets: Binding(get: { item.sets ?? 1 }, set: { v in set { $0.sets = v } }),
            value: Binding(get: { item.isTime ? (item.durationSec ?? 30) : (item.reps ?? 10) }, set: { v in set { if $0.isTime { $0.durationSec = v } else { $0.reps = v; $0.amrap = nil } } }),
            rest: Binding(get: { item.restSec ?? 0 }, set: { v in set { $0.restSec = v } }),
            volume: isSum && !item.isTime ? Binding(get: { item.reps ?? 0 }, set: { v in set { $0.reps = v; $0.sets = 1; $0.amrap = nil } }) : nil,
            showsRest: !isSum, toMax: toMax, live: true, showsSets: showsSets, onReplace: onReplace, onRemove: onRemove)
    }
}
