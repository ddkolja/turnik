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
    struct Ex: Codable, Equatable { let id: String; let nameRu: String; let nameEn: String?; let exerciseType: String? }
    var id: String
    var exercise: Ex
    var sets: Int?
    var reps: Int?
    var durationSec: Int?
    var restSec: Int?
    /// Общий объём «по подходам», повторов.
    var volume: Int?
    var weightKg: Double?
    var amrap: Bool?
    var targetReps: Int?

    /// Объём, который предстоит набрать: свой или подходы × круги × повторы.
    func total(cycles: Int) -> Int { volume ?? max(sets ?? 1, 1) * max(cycles, 1) * (reps ?? 10) }
    /// «По подходам»: большой объём набирают порциями (правило движка, `PlanStep.volumeFrom`), остальное — обычные подходы.
    func isVolume(cycles: Int) -> Bool {
        let r = reps ?? 10, plain = max(sets ?? 1, 1) * max(cycles, 1) * r
        return !isTime && (r >= PlanStep.volumeFrom || (total(cycles: cycles) >= PlanStep.volumeFrom && total(cycles: cycles) != plain))
    }
    /// Сколько подходов и по сколько повторов — так же, как их соберёт движок.
    func asSets(cycles: Int) -> (sets: Int, reps: Int) {
        let r = max(1, reps ?? 10), n = max(sets ?? 1, 1) * max(cycles, 1), t = total(cycles: cycles)
        if t == n * r { return (n, r) }
        return n == 1 ? (1, t) : ((t + r - 1) / r, r)
    }
    var isTime: Bool { exercise.exerciseType == "TIME" || ((durationSec ?? 0) > 0 && (reps ?? 0) == 0) }
    var line: String {
        let s = max(sets ?? 1, 1)
        let v = isTime ? "\(durationSec ?? 0) \(tr("с"))" : "\(reps ?? 0)"
        return s > 1 ? "\(s) × \(v)" : (isTime ? v : "× \(v)")
    }
}

/// Строка списка на карточке: упражнение или лесенка (одно упражнение несколько раз подряд).
enum CardLine: Identifiable {
    case one(CardItem), ladder([CardItem], open: Bool)
    var id: String { switch self { case .one(let i): i.id; case .ladder(let r, _): "ladder-\(r[0].id)" } }
    var ids: Set<String> { switch self { case .one(let i): [i.id]; case .ladder(let r, _): Set(r.map(\.id)) } }

    static func list(_ main: [CardItem], open: Set<String>, flat: Bool) -> [CardLine] {
        if flat { return main.map { .one($0) } }
        return consecutiveRuns(main) { $0.exercise.id }.flatMap { r -> [CardLine] in
            guard r.count > 1 else { return [.one(r[0])] }
            let isOpen = open.contains(r[0].id)
            return [.ladder(r, open: isOpen)] + (isOpen ? r.map { .one($0) } : [])
        }
    }
    /// «2, 3, 4, 3, 2»; несколько подходов — «5 × 10».
    static func steps(_ r: [CardItem]) -> String {
        r.map { i in
            let n = max(i.sets ?? 1, 1), v = i.isTime ? "\(i.durationSec ?? 0) \(tr("с"))" : (i.reps ?? 0) > 0 ? "\(i.reps!)" : tr("макс")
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
                ItemEditor(item: it, bySets: card.map(bySets) ?? false, cycles: card?.cycles ?? 1, onSave: { upd in
                    change(.main) { c in if let i = c.main.firstIndex(where: { $0.id == upd.id }) { c.main[i] = upd } }
                }, onReplace: { replacing = it }, onRemove: { change(.main) { c in c.main.removeAll { $0.id == it.id } } })
                .presentationDetents([.large])
            }
            .sheet(item: $replacing) { old in
                ExercisePicker(similarTo: old.exercise.id) { ex in
                    let t = ex.exerciseType == "TIME"
                    change(.main) { c in
                        guard let i = c.main.firstIndex(where: { $0.id == old.id }) else { return }
                        // «По подходам» объём остаётся: было 50 — и у нового 50.
                        let volume = bySets(c) && !t && c.main[i].isVolume(cycles: c.cycles) ? c.main[i].total(cycles: c.cycles) : nil
                        c.main[i].exercise = .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType)
                        c.main[i].reps = t ? nil : (ex.defaultReps ?? 10); c.main[i].durationSec = t ? (ex.defaultDurationSec ?? 30) : nil
                        c.main[i].volume = volume; c.main[i].weightKg = nil; c.main[i].amrap = nil; c.main[i].targetReps = nil
                    }
                }
            }
            .sheet(isPresented: $adding) {
                ExercisePicker { ex in
                    let t = ex.exerciseType == "TIME"
                    let it = CardItem(id: "n-\(UUID().uuidString)", exercise: .init(id: ex.id, nameRu: ex.nameRu, nameEn: nil, exerciseType: ex.exerciseType),
                                      sets: ex.defaultSets ?? 1, reps: t ? nil : (ex.defaultReps ?? 10), durationSec: t ? (ex.defaultDurationSec ?? 30) : nil, restSec: 60)
                    change(.main) { $0.main.append(it) }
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
            case .format: draft.format = c.format
            case .warmup: draft.warmup = .init(include: c.warmup.include, selected: c.warmup.selected)
            case .cooldown: draft.cooldown = .init(include: c.cooldown.include, selected: c.cooldown.selected)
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
            heroSection(c)
            formatSection(c)
            Section {
                if !bySets(c) {   // в «подходах» кругов нет, отдых — у каждого упражнения
                Stepper(value: Binding(get: { card?.cycles ?? c.cycles }, set: { v in change(.main) { $0.cycles = v } }), in: 1...100) {
                    LabeledContent(tr("Круги"), value: "\(card?.cycles ?? c.cycles)")
                }.accessibilityIdentifier("card-cycles")
                SecondsField(title: commonRest(c) == nil ? tr("Отдых у всех (сейчас разный)") : tr("Отдых у всех"),
                             value: Binding(get: { card.flatMap(commonRest) ?? 0 }, set: { setAllRest($0) }), live: true, id: "card-rest")
                if c.cycles > 1 {
                    SecondsField(title: tr("Отдых между кругами"), value: Binding(get: { card?.cycleRestSec ?? c.cycleRestSec }, set: { v in change(.cycleRest) { $0.cycleRestSec = v } }), live: true, id: "card-cycle-rest")
                }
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
            phaseSection(tr("Разминка"), id: "warmup", binding: Binding(get: { card?.warmup ?? c.warmup }, set: { v in change(.warmup) { $0.warmup = v } }))
            Section {
                let lines = CardLine.list(c.main, open: openLadders, flat: reorder)
                ForEach(lines) { l in
                    switch l {
                    case .ladder(let r, let open):
                    Button { withAnimation { if open { openLadders.remove(r[0].id) } else { openLadders.insert(r[0].id) } } } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(r[0].exercise.nameRu).foregroundStyle(T.text)
                                Spacer()
                                if !r.contains(where: { $0.isTime || ($0.reps ?? 0) == 0 }) { Text(tf("всего %@", r.reduce(0) { $0 + $1.total(cycles: c.cycles) })).foregroundStyle(T.textSecondary).monospacedDigit() }
                                Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(T.textSecondary)
                            }
                            Text(CardLine.steps(r)).font(.subheadline).foregroundStyle(T.textSecondary).monospacedDigit()
                        }
                    }.accessibilityIdentifier("card-ladder-\(r[0].exercise.id)")
                    case .one(let it):
                    Button { editing = it } label: {
                        HStack {
                            Text(it.exercise.nameRu).foregroundStyle(T.text)
                            Spacer()
                            if bySets(c), !it.isTime, !it.isVolume(cycles: c.cycles) {
                                let n = it.asSets(cycles: c.cycles)
                                Text(n.sets > 1 ? "\(n.sets) × \(n.reps)" : "× \(n.reps)").foregroundStyle(T.textSecondary).monospacedDigit()
                            } else if bySets(c), !it.isTime {
                                Text(tf("всего %@", it.total(cycles: c.cycles))).foregroundStyle(T.textSecondary).monospacedDigit()
                            } else {
                                Text(it.line).foregroundStyle(T.textSecondary).monospacedDigit()
                                if !bySets(c), it.id != c.main.last?.id { Text("· \(it.restSec ?? 0) \(tr("с"))").font(.caption).foregroundStyle(T.textSecondary).monospacedDigit() }
                            }
                        }
                    }.accessibilityIdentifier("card-item-\(it.exercise.id)")
                    }
                }
                .onDelete { idx in let gone = idx.reduce(into: Set<String>()) { $0.formUnion(lines[$1].ids) }; change(.main) { $0.main.removeAll { gone.contains($0.id) } } }
                // Перестановка — по отдельным строкам: лесенки раскрываются кнопкой «Порядок».
                .onMove(perform: lines.count == c.main.count && !lines.contains { if case .ladder = $0 { true } else { false } }
                        ? { from, to in change(.main) { $0.main.move(fromOffsets: from, toOffset: to) } } : nil)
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
            phaseSection(tr("Заминка"), id: "cooldown", binding: Binding(get: { card?.cooldown ?? c.cooldown }, set: { v in change(.cooldown) { $0.cooldown = v } }))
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
                    if let f = c.format, let t = ExLabels.formats[f] { badge(t.uppercased(), color: T.accentText) }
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

    private func bySets(_ c: CardData) -> Bool { c.format == "SETS_REPS" }

    /// Вид — под себя: по кругам или по подходам; помнится для этой тренировки на всех устройствах.
    private func formatSection(_ c: CardData) -> some View {
        Section {
            Picker("", selection: Binding(get: { bySets(card ?? c) }, set: { setFormat($0 ? "SETS_REPS" : "CIRCUIT") })) {
                Text(tr("По кругам")).tag(false); Text(tr("По подходам")).tag(true)
            }.pickerStyle(.segmented).accessibilityIdentifier("card-by-sets")
            if !bySets(c) {
                Picker(tr("Формат"), selection: Binding(get: { card?.format ?? c.format ?? "CIRCUIT" }, set: { setFormat($0) })) {
                    ForEach(["CIRCUIT", "MAX_REPS", "FOR_TIME", "AMRAP", "EMOM", "TABATA"], id: \.self) { Text(ExLabels.formats[$0] ?? $0).tag($0) }
                }.accessibilityIdentifier("card-format")
            }
        } footer: {
            switch c.format ?? "CIRCUIT" {
            case "CIRCUIT": Text(tr("Все упражнения по очереди, затем следующий круг."))
            case "SETS_REPS": Text(tr("Все подходы упражнения подряд, затем следующее. От 100 повторов — любыми порциями."))
            default: EmptyView()
            }
        }.listRowBackground(T.surface)
    }

    private func setFormat(_ v: String) {
        guard let c = card, (c.format ?? "CIRCUIT") != v else { return }
        // Из подходов в круги: кругов столько, сколько было подходов, по одному подходу в круге.
        let most = c.main.compactMap(\.sets).max() ?? 1
        if bySets(c), most > 1 {
            change(.format, .main) { c in
                c.format = v; c.cycles = min(100, max(c.cycles, most))
                for i in c.main.indices { c.main[i].sets = 1 }
            }
        } else { change(.format) { $0.format = v } }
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
            if !WorkoutPrefs.bool(id == "warmup" ? WorkoutPrefs.warmupOn : WorkoutPrefs.cooldownOn) {
                Text(tr("Выключено в настройках тренировки")).foregroundStyle(T.textSecondary).accessibilityIdentifier("card-\(id)-off")
            } else if p.options.isEmpty {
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
            // До сборки 39 вид хранился только на телефоне.
            let key = "format.\(target.id)"
            if let old = UserDefaults.standard.string(forKey: key) {
                UserDefaults.standard.removeObject(forKey: key)
                if !old.isEmpty, old != c.format { setFormat(old) }
            }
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
        func pick(_ p: CardPhase, _ on: String) -> String { (!p.include || p.selected == nil) ? "none" : WorkoutPrefs.routine(p.selected!, on) }
        let warm = pick(c.warmup, WorkoutPrefs.warmupOn), cool = pick(c.cooldown, WorkoutPrefs.cooldownOn)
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
    /// Круги, вид, отдых и основная часть с правками — тем же видом, что в плане.
    var editJSON: Data? {
        let sets = format == "SETS_REPS"
        let items: [[String: Any]] = main.enumerated().map { n, it in
            var ex: [String: Any] = ["id": it.exercise.id, "nameRu": it.exercise.nameRu]
            if let v = it.exercise.nameEn { ex["nameEn"] = v }
            if let v = it.exercise.exerciseType { ex["exerciseType"] = v }
            // Отдых после последнего упражнения круга — это отдых между кругами.
            var d: [String: Any] = ["id": it.id, "exercise": ex, "sets": it.sets ?? 1, "restSec": it.restSec ?? 0, "restFixed": n < main.count - 1]
            if it.isTime { d["durationSec"] = it.durationSec ?? 30 } else if let r = it.reps { d["reps"] = r }
            if sets, !it.isTime { d["targetReps"] = it.total(cycles: cycles) } else if let v = it.targetReps { d["targetReps"] = v }
            if let v = it.weightKg { d["weightKg"] = v }
            if let v = it.amrap { d["amrap"] = v }
            return d
        }
        return try? JSONSerialization.data(withJSONObject: ["cycles": cycles, "main": items, "format": format ?? "CIRCUIT", "cycleRestSec": cycleRestSec, "cycleRestExact": true])
    }
}

extension Notification.Name {
    /// Своя версия тренировки изменилась: список показывает её вид и круги.
    static let turnikVersionSaved = Notification.Name("turnik.versionSaved")
}

/// Правка одного упражнения: подходы, повторы или секунды, отдых; «по подходам» — одно число «всего».
/// Каждое изменение сохраняется сразу, закрыть окно можно как угодно.
private struct ItemEditor: View {
    @State var item: CardItem
    let bySets: Bool
    let cycles: Int
    let onSave: (CardItem) -> Void
    var onReplace: (() -> Void)?
    var onRemove: (() -> Void)?

    private func set(_ f: (inout CardItem) -> Void) { var n = item; f(&n); item = n; onSave(n) }

    private var volumeMode: Bool { bySets && item.isVolume(cycles: cycles) }
    private var plainSets: Bool { bySets && !item.isTime }

    /// «По подходам»: число подходов и повторов вместо прежней суммы.
    private func setPlain(sets n: Int, reps r: Int) {
        set {
            $0.reps = r; $0.targetReps = nil
            if n % max(cycles, 1) == 0 { $0.sets = n / max(cycles, 1); $0.volume = nil } else { $0.volume = n * r }
        }
    }

    var body: some View {
        ExerciseEditSheet(
            exerciseId: item.exercise.id, name: item.exercise.nameRu, isTime: item.isTime,
            sets: Binding(get: { plainSets ? item.asSets(cycles: cycles).sets : item.sets ?? 1 },
                          set: { v in if plainSets { setPlain(sets: v, reps: item.asSets(cycles: cycles).reps) } else { set { $0.sets = v } } }),
            value: Binding(get: { item.isTime ? (item.durationSec ?? 30) : plainSets ? item.asSets(cycles: cycles).reps : (item.reps ?? 10) },
                           set: { v in if plainSets { setPlain(sets: item.asSets(cycles: cycles).sets, reps: v) } else { set { if $0.isTime { $0.durationSec = v } else { $0.reps = v } } } }),
            rest: Binding(get: { item.restSec ?? 0 }, set: { v in set { $0.restSec = v } }),
            volume: volumeMode ? Binding(get: { item.total(cycles: cycles) }, set: { v in set { $0.volume = v } }) : nil,
            showsRest: !volumeMode, live: true, onReplace: onReplace, onRemove: onRemove)
    }
}
