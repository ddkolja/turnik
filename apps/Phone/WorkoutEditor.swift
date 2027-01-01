import SwiftUI
import TurnikEngine

// Создание и правка своей тренировки: название, круги и отдых, строки по частям (разминка / основная / заминка),
// выбор упражнения из каталога. Правила проверки — на сервере (internal/catalog/workouts.go), здесь только удобство.

struct ExerciseRow: Decodable, Identifiable, Hashable {
    let id: String
    let nameRu: String
    let category: String
    let muscleGroupPrimary: String
    let difficulty: Int
    let exerciseType: String
    /// По нему находится записанное голосом название.
    let legacyId: String?
    let defaultReps: Int?
    let defaultSets: Int?
    let defaultDurationSec: Int?
    let nameEn: String?
    let perSide: Bool?
    var equipment: [String]?
    var aliases: String?
    var variantGroup: String?
    var repsOnly: Bool?   // приседания: только повторы, без секунд
    var similar: SimilarExercise { SimilarExercise(id: id, muscle: muscleGroupPrimary, type: exerciseType, difficulty: difficulty, variantGroup: variantGroup, equipment: equipment ?? [], name: nameRu) }
}

/// Активная площадка человека: прячет упражнения, для которых здесь нет снаряда (правило старого приложения).
/// Упражнения без снаряда места остаются всегда.
struct PlaceFilter {
    static let key = "pickGym"   // переключатель запоминается
    private static let placeEquipment: Set<String> = ["gym_machine", "outdoor_machine", "high_bar", "low_bar", "parallel_bars", "rings", "rotating-bar", "log", "box", "bench"]
    let name: String, kind: String, ids: Set<String>
    func allows(_ e: ExerciseRow) -> Bool {
        !(e.equipment ?? []).contains(where: Self.placeEquipment.contains) || ids.contains(e.id)
    }
    var title: String { kind == "STREET" ? tf("Только то, что есть на площадке «%@»", name) : tf("Только то, что есть в зале «%@»", name) }
    static func active() async -> PlaceFilter? {
        guard let g = (try? await API.shared.gyms())?.first(where: \.isActive) else { return nil }
        return PlaceFilter(name: g.name, kind: g.kind, ids: Set(g.exerciseIds))
    }
}

struct WorkoutDetail: Decodable {
    struct Item: Decodable {
        let exerciseId: String
        let nameRu: String
        let exerciseType: String
        let phase: String
        let sets: Int?
        let reps: Int?
        let durationSec: Int?
        let restSec: Int?
    }
    let id: String
    let name: String
    let cycles: Int
    let cycleRestSec: Int
    let restBetweenExerciseSec: Int
    let own: Bool
    let format: String?
    let items: [Item]
}

struct DraftItem: Identifiable, Equatable {
    let id = UUID()
    var exerciseId: String
    var name: String
    var type: String
    var phase: String
    var sets = 1
    var reps = 10
    var duration = 30
    var rest = 60
    /// Есть только в своей версии, в самой тренировке этих полей нет.
    var weightKg: Double?
    var amrap: Bool?
    /// Номер круга, если круги состоят из разных упражнений.
    var roundNo: Int?
}

@MainActor
final class EditorModel: ObservableObject {
    let workoutId: String?
    @Published var name = ""
    @Published var cycles = 1
    @Published var cycleRest = 90
    @Published var between = 60
    @Published var format = "CIRCUIT"
    @Published var toMax = false
    var canMax: Bool { format == "CIRCUIT" || format == "SETS_REPS" }
    var isMax: Bool { toMax && canMax }
    @Published var items: [DraftItem] = []
    @Published var error = ""
    @Published var busy = false

    init(workoutId: String? = nil) { self.workoutId = workoutId; original = snapshot }

    /// Есть ли что терять при «Отмена».
    private var original = ""
    private var snapshot: String { "\(name)|\(cycles)|\(cycleRest)|\(between)|\(format)|\(toMax)|\(items)" }
    var changed: Bool { snapshot != original }

    func load() async {
        guard let id = workoutId else { return }
        do {
            let d = try await API.shared.workout(id: id)
            name = d.name; cycles = d.cycles; cycleRest = d.cycleRestSec; between = d.restBetweenExerciseSec
            let rest = d.items.filter { $0.phase != "MAIN" }.map { DraftItem(exerciseId: $0.exerciseId, name: $0.nameRu, type: $0.exerciseType, phase: $0.phase,
                                            sets: $0.sets ?? 1, reps: $0.reps ?? 10, duration: $0.durationSec ?? 30, rest: $0.restSec ?? between) }
            // Правим то, что человек видит на карточке, — со своими числами, а не записанное когда-то.
            await CardDrafts.send(id)
            var c = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: id))
            CardDrafts.read(id)?.apply(to: &c)
            format = c.shape; toMax = c.isMax; cycles = c.cycles; cycleRest = c.cycleRestSec
            let main = c.main.map { i -> DraftItem in
                var x = DraftItem(exerciseId: i.exercise.id, name: i.exercise.nameRu, type: i.isTime ? "TIME" : "REPS", phase: "MAIN",
                                  sets: i.sets ?? 1, reps: max(1, i.reps ?? 10), duration: i.durationSec ?? 30, rest: i.restSec ?? between)
                if format == "SETS_REPS" { x.sets = min(100, x.sets * cycles) }
                x.roundNo = i.roundNo
                x.weightKg = i.weightKg; x.amrap = i.amrap
                return x
            }
            if format == "SETS_REPS" { cycles = 1 }
            items = rest.filter { $0.phase == "WARMUP" } + main + rest.filter { $0.phase != "WARMUP" }
            original = snapshot
        } catch { self.error = loadText(error) }
    }

    func add(_ e: ExerciseRow, phase: String) {
        var it = DraftItem(exerciseId: e.id, name: e.nameRu, type: e.exerciseType, phase: phase)
        it.reps = max(1, e.defaultReps ?? 10); it.duration = max(1, e.defaultDurationSec ?? 30)
        it.sets = phase == "MAIN" && format == "SETS_REPS" ? max(1, e.defaultSets ?? 3) : 1
        it.rest = between
        if phase == "MAIN", format == "VOLUME" { it.reps = 100 }
        items.append(it)
    }

    var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && items.contains { $0.phase == "MAIN" } && !busy }

    var ownRounds: Bool { !["SETS_REPS", "LADDER", "VOLUME"].contains(format) && items.contains { $0.roundNo != nil } }

    var ladders: [[DraftItem]] { consecutiveRuns(items.filter { $0.phase == "MAIN" }) { $0.exerciseId } }

    /// Ступени на месте прежних строк этого упражнения.
    func setLadder(_ ids: Set<UUID>, _ numbers: [Int], rest: Int) {
        guard let at = items.firstIndex(where: { ids.contains($0.id) }) else { return }
        let old = items[at]
        items.removeAll { ids.contains($0.id) }
        items.insert(contentsOf: numbers.map { n in
            var x = DraftItem(exerciseId: old.exerciseId, name: old.name, type: old.type, phase: old.phase)
            x.reps = old.type == "TIME" ? old.reps : n; x.duration = old.type == "TIME" ? n : old.duration
            x.rest = rest; x.weightKg = old.weightKg
            return x
        }, at: at)
    }

    /// Другой формат у собираемой тренировки: круги и подходы переходят друг в друга, у лесенки каждая строка — ступень.
    func setFormat(_ v: String) {
        guard v != format else { return }
        let main = items.indices.filter { items[$0].phase == "MAIN" }
        if format == "LADDER" {   // от лесенки остаётся упражнение с верхней ступенью
            let keep = Set(ladders.compactMap { r in r.max { ($0.type == "TIME" ? $0.duration : $0.reps) < ($1.type == "TIME" ? $1.duration : $1.reps) }?.id })
            items.removeAll { $0.phase == "MAIN" && !keep.contains($0.id) }
        } else if v == "VOLUME" {   // общее число — всё, что было в кругах и подходах
            for i in main { items[i].reps = min(10000, items[i].reps * items[i].sets * (items[i].roundNo == nil ? cycles : 1)); items[i].sets = 1; items[i].roundNo = nil; items[i].amrap = nil }
            cycles = 1
        } else if format == "VOLUME" {   // общее число одним подходом не делают
            for i in main { items[i].reps = min(items[i].reps, 10) }
        } else if v == "SETS_REPS" {
            for i in main {
                if items[i].roundNo == nil { items[i].sets = min(100, items[i].sets * cycles) }
                items[i].roundNo = nil
            }
            cycles = 1
        } else if v == "LADDER" {
            for i in main { items[i].sets = 1; items[i].roundNo = nil; items[i].amrap = nil }
            cycles = 1
        } else if format == "SETS_REPS" {
            cycles = min(100, max(cycles, main.map { items[$0].sets }.max() ?? 1))
            for i in main { items[i].sets = 1 }
        }
        format = v
    }

    /// Номера кругов после перестановок, удалений и добавлений: пишутся перед сохранением.
    private func settle() {
        guard ownRounds else { return }
        let main = items.indices.filter { items[$0].phase == "MAIN" }
        for (n, i) in main.enumerated() where items[i].roundNo == nil { items[i].roundNo = n > 0 ? items[main[n - 1]].roundNo : 1 }
        let r = settleRounds(main.map { items[$0].roundNo })
        for (n, i) in main.enumerated() { items[i].roundNo = r[n] }
        cycles = r.compactMap { $0 }.max() ?? 1
    }

    func body() throws -> Data {
        settle()
        let rows: [[String: Any]] = items.map { i in
            var d: [String: Any] = ["exerciseId": i.exerciseId, "phase": i.phase, "sets": i.sets]
            if i.type == "TIME" { d["durationSec"] = i.duration } else { d["reps"] = i.reps }
            if i.phase == "MAIN" { d["restSec"] = i.rest; if let r = i.roundNo { d["roundNo"] = r } }
            return d
        }
        return try JSONSerialization.data(withJSONObject: ["name": name, "cycles": cycles, "cycleRestSec": cycleRest,
                                                            "restBetweenExerciseSec": between, "format": isMax && format == "CIRCUIT" ? "MAX_REPS" : format, "items": rows])
    }

    func save() async -> Bool {
        busy = true; defer { busy = false }
        do {
            let b = try body()
            // Подходы «на максимум»: порядок хранит тренировка, признак — своя версия.
            let maxSets = isMax && format == "SETS_REPS"
            if let id = workoutId {
                try await API.shared.updateWorkout(id: id, body: b)
                CardDrafts.drop(id)
                let main = items.filter { $0.phase == "MAIN" }
                if main.contains(where: { $0.weightKg != nil || $0.amrap != nil }) || maxSets {   // вес и «на максимум» хранит только своя версия
                    CardDrafts.write(id, CardDraft(cycles: cycles, main: main.map {
                        CardItem(id: $0.id.uuidString, exercise: .init(id: $0.exerciseId, nameRu: $0.name, nameEn: nil, exerciseType: $0.type), sets: $0.sets,
                                 reps: $0.type == "TIME" ? nil : $0.reps, durationSec: $0.type == "TIME" ? $0.duration : nil, restSec: $0.rest, weightKg: $0.weightKg, amrap: $0.amrap, roundNo: $0.roundNo)
                    }, toMax: maxSets ? true : nil))
                    _ = await CardDrafts.send(id)
                }
                NotificationCenter.default.post(name: .turnikVersionSaved, object: nil)
            } else {
                let id = try await API.shared.createWorkout(body: b)
                if maxSets, !id.isEmpty { CardDrafts.write(id, CardDraft(toMax: true)); _ = await CardDrafts.send(id) }
            }
            return true
        } catch { self.error = errorText(error); return false }
    }
}

struct WorkoutEditor: View {
    @StateObject private var e: EditorModel
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void
    @State private var picking: String?
    @State private var askCancel = false
    private struct LadderPick: Identifiable { let ids: Set<UUID>; var id: UUID { ids.first! } }
    @State private var ladder: LadderPick?

    init(workoutId: String? = nil, onSaved: @escaping () -> Void) {
        _e = StateObject(wrappedValue: EditorModel(workoutId: workoutId)); self.onSaved = onSaved
    }

    private let phases = [("WARMUP", tr("Разминка")), ("MAIN", tr("Основная часть")), ("COOLDOWN", tr("Заминка"))]

    var body: some View {
        NavigationStack {
            Form {
                if !e.error.isEmpty { Section { Text(e.error).foregroundStyle(.red).accessibilityIdentifier("editor-error") } }
                Section(tr("Название")) {
                    TextField(tr("Например, «Утро на турнике»"), text: $e.name).accessibilityIdentifier("editor-name")
                }
                Section(tr("Параметры")) {
                    Picker(tr("Формат"), selection: Binding(get: { e.format }, set: { e.setFormat($0) })) {
                        ForEach(["CIRCUIT", "SETS_REPS", "LADDER", "VOLUME", "AMRAP", "EMOM", "TABATA"], id: \.self) { Text(ExLabels.formats[$0] ?? $0).tag($0) }
                    }.accessibilityIdentifier("editor-format")
                    if e.canMax { Toggle(tr("На максимум"), isOn: $e.toMax).tint(T.accent).accessibilityIdentifier("editor-to-max") }
                    if !["SETS_REPS", "LADDER", "VOLUME"].contains(e.format) {
                    if e.ownRounds { LabeledContent(tr("Круги"), value: "\(e.cycles)") }   // круги расписаны строками
                    else { Stepper(tf("Кругов: %@", e.cycles), value: $e.cycles, in: 1...100).accessibilityIdentifier("editor-cycles") }
                    SecondsField(title: tr("Отдых между кругами"), value: $e.cycleRest, step: 10, id: "editor-cycle-rest")
                    }
                    if e.format != "VOLUME" {
                    SecondsField(title: tr("Отдых между упражнениями"), value: $e.between, id: "editor-between")
                    RestPresets(values: [0, 15, 30, 45, 60, 90], current: nil, idPrefix: "editor-all") { v in
                        e.between = v
                        for i in e.items.indices where e.items[i].phase == "MAIN" { e.items[i].rest = v }
                    }
                    Text(tr("Кнопки выше ставят отдых между упражнениями и у всех упражнений сразу; у каждого его можно поменять отдельно.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                }
                ForEach(phases, id: \.0) { code, title in
                    if code == "MAIN", e.format == "LADDER" { ladders(title) } else {
                    Section(title) {
                        ForEach($e.items.filter { $0.wrappedValue.phase == code }) { $it in row($it) }
                            .onDelete { idx in
                                let ids = e.items.filter { $0.phase == code }.map(\.id)
                                for i in idx { e.items.removeAll { $0.id == ids[i] } }
                            }
                            .onMove { from, to in
                                var part = e.items.filter { $0.phase == code }
                                part.move(fromOffsets: from, toOffset: to)
                                var it = part.makeIterator()
                                e.items = e.items.map { $0.phase == code ? it.next()! : $0 }
                            }
                        Button { picking = code } label: { Label(tr("Добавить упражнение"), systemImage: "plus.circle.fill") }
                            .accessibilityIdentifier("editor-add-\(code)")
                    }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(e.workoutId == nil ? tr("Новая тренировка") : tr("Правка")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { if e.changed { askCancel = true } else { dismiss() } }.accessibilityIdentifier("editor-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button(e.busy ? "…" : tr("Сохранить")) { Task { if await e.save() { onSaved(); dismiss() } } }
                        .disabled(!e.canSave).accessibilityIdentifier("editor-save")
                }
                ToolbarItem(placement: .bottomBar) { EditButton() }
            }
            .sheet(item: Binding(get: { picking.map(Pick.init) }, set: { picking = $0?.phase })) { p in
                ExercisePicker {
                    e.add($0, phase: p.phase)
                    if p.phase == "MAIN", e.format == "LADDER", let new = e.items.last { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { ladder = LadderPick(ids: [new.id]) } }
                }
            }
            .sheet(item: $ladder) { l in
                if let first = e.items.first(where: { l.ids.contains($0.id) }) {
                    LadderSheet(name: first.name, isTime: first.type == "TIME", start: e.items.filter { l.ids.contains($0.id) }.map { $0.type == "TIME" ? $0.duration : $0.reps },
                                startRest: first.rest, limit: 60 - e.items.filter { $0.phase == "MAIN" && !l.ids.contains($0.id) }.count,
                                onSave: { e.setLadder(l.ids, $0, rest: $1) }, onRemove: { e.items.removeAll { l.ids.contains($0.id) } })
                }
            }
            .task { await e.load() }
            .unsavedGuard(e.changed, ask: $askCancel) { dismiss() }
        }
    }

    /// Соседи по той же части тренировки (разминка/основная/заминка): переставлять можно только внутри неё.
    private func peers(of id: UUID) -> [Int] {
        guard let me = e.items.first(where: { $0.id == id }) else { return [] }
        return e.items.indices.filter { e.items[$0].phase == me.phase }
    }
    private func canShift(_ id: UUID, by d: Int) -> Bool {
        let p = peers(of: id); guard let k = p.firstIndex(where: { e.items[$0].id == id }) else { return false }
        return p.indices.contains(k + d)
    }
    private func shift(_ id: UUID, by d: Int) {
        let p = peers(of: id)
        guard let k = p.firstIndex(where: { e.items[$0].id == id }), p.indices.contains(k + d) else { return }
        withAnimation { e.items.swapAt(p[k], p[k + d]) }
    }

    private struct Pick: Identifiable { let phase: String; var id: String { phase } }

    /// Лесенка: строка — упражнение со всеми ступенями.
    private func ladders(_ title: String) -> some View {
        let runs = e.ladders
        return Section(title) {
            ForEach(runs, id: \.[0].id) { r in
                Button { ladder = LadderPick(ids: Set(r.map(\.id))) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r[0].name).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.text)
                        Text(r.map { "\($0.type == "TIME" ? $0.duration : $0.reps)" }.joined(separator: ", ")).font(.subheadline).foregroundStyle(T.textSecondary).monospacedDigit()
                        Text(tf("Отдых %@ с", r[0].rest)).font(.caption).foregroundStyle(T.textSecondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.accessibilityIdentifier("editor-ladder")
            }
            .onDelete { idx in let gone = Set(idx.flatMap { runs[$0].map(\.id) }); e.items.removeAll { gone.contains($0.id) } }
            .onMove { from, to in
                var l = runs; l.move(fromOffsets: from, toOffset: to)
                var it = l.flatMap { $0 }.makeIterator()
                e.items = e.items.map { $0.phase == "MAIN" ? it.next()! : $0 }
            }
            Button { picking = "MAIN" } label: { Label(tr("Добавить упражнение"), systemImage: "plus.circle.fill") }.accessibilityIdentifier("editor-add-MAIN")
        }
    }

    @ViewBuilder private func row(_ it: Binding<DraftItem>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(it.wrappedValue.name).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 8)
                Button { shift(it.wrappedValue.id, by: -1) } label: { Image(systemName: "arrow.up").frame(width: 36, height: 36) }
                    .buttonStyle(.borderless).disabled(!canShift(it.wrappedValue.id, by: -1)).accessibilityLabel(tr("Выше")).accessibilityIdentifier("ex-up")
                Button { shift(it.wrappedValue.id, by: 1) } label: { Image(systemName: "arrow.down").frame(width: 36, height: 36) }
                    .buttonStyle(.borderless).disabled(!canShift(it.wrappedValue.id, by: 1)).accessibilityLabel(tr("Ниже")).accessibilityIdentifier("ex-down")
            }
            if e.isMax, it.wrappedValue.phase == "MAIN" {
                LabeledContent(it.wrappedValue.type == "TIME" ? tr("Время") : tr("Повторы"), value: tr("макс")).font(.subheadline)
            } else if it.wrappedValue.type == "TIME" {
                SecondsField(title: tr("Время"), value: it.duration, range: 1...3600, live: true, id: "ex-duration")
            } else {
                SecondsField(title: e.format == "VOLUME" && it.wrappedValue.phase == "MAIN" ? tr("Сколько всего") : tr("Повторы"), value: Binding(get: { it.wrappedValue.reps }, set: { it.wrappedValue.reps = $0; it.wrappedValue.amrap = nil }), range: 1...10000, step: 1, unit: "", live: true, id: "ex-reps")
            }
            if it.wrappedValue.phase == "MAIN" {
                if e.format == "SETS_REPS" || it.wrappedValue.sets > 1 { Stepper(tf("Подходов: %@", it.wrappedValue.sets), value: it.sets, in: 1...100).font(.subheadline) }
                if e.format != "VOLUME" { SecondsField(title: tr("Отдых после"), value: it.rest, live: true, id: "ex-rest") }
            }
        }.padding(.vertical, 2)
    }
}

struct ExercisePicker: View {
    /// При замене — упражнение, которое меняют: похожие на него идут первыми.
    var similarTo: String? = nil
    var onPick: (ExerciseRow) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var all: [ExerciseRow] = []
    @State private var query = ""
    @State private var category = ""
    @State private var error = ""
    @State private var creating = false
    @State private var place: PlaceFilter?
    @AppStorage(PlaceFilter.key) private var onlyPlace = false

    private var categories: [String] { Array(Set(all.map(\.category))).sorted() }
    private var filtered: [ExerciseRow] {
        find(all.filter { fits($0) && (!onlyPlace || place?.allows($0) != false) })
    }
    private func fits(_ x: ExerciseRow) -> Bool { category.isEmpty || x.category == category }
    /// Сколько найденного спрятал переключатель площадки.
    private var hiddenByPlace: Int { onlyPlace && !query.isEmpty ? find(all.filter { fits($0) && place?.allows($0) == false }).count : 0 }
    private func find(_ base: [ExerciseRow]) -> [ExerciseRow] {
        ExerciseSearch.filter(base, query: query) { (name: $0.nameRu, alt: [$0.nameEn, $0.aliases].compactMap { $0 }.joined(separator: " "), desc: nil) }
    }
    /// Похожие на заменяемое упражнение (пока ничего не искали).
    private var similar: [ExerciseRow] {
        guard query.isEmpty, let id = similarTo, let ref = all.first(where: { $0.id == id }) else { return [] }
        let ids = SimilarExercise.rank(filtered.map(\.similar), like: ref.similar).prefix(8).map(\.id)
        return ids.compactMap { i in filtered.first { $0.id == i } }
    }
    private var shown: [ExerciseRow] { let s = Set(similar.map(\.id)); return filtered.filter { !s.contains($0.id) } }
    static func categoryName(_ c: String) -> String {
        ["STRENGTH": tr("Сила"), "CARDIO": tr("Кардио"), "FLEXIBILITY": tr("Гибкость"), "BALANCE": tr("Баланс"), "WARMUP": tr("Разминка"),
         "COOLDOWN": tr("Заминка"), "BREATHING": tr("Дыхание"), "VOCAL": tr("Голос"), "EYES": tr("Глаза")][c] ?? c
    }

    var body: some View {
        NavigationStack {
            List {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip(tr("Все"), category.isEmpty) { category = "" }
                        ForEach(categories, id: \.self) { c in chip(Self.categoryName(c), category == c) { category = c } }
                    }
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                if let place { Toggle(place.title, isOn: $onlyPlace).tint(T.accent).listRowBackground(T.surface).accessibilityIdentifier("pick-place") }
                if hiddenByPlace > 0 {
                    Button(tf("Ещё %@ не на вашей площадке — показать", hiddenByPlace)) { onlyPlace = false }.listRowBackground(T.surface).accessibilityIdentifier("pick-show-hidden")
                }
                if !query.isEmpty, !all.isEmpty, filtered.isEmpty {
                    Text(tr("Ничего не найдено")).foregroundStyle(T.textSecondary).listRowBackground(T.surface)
                    Button { creating = true } label: { Label(tr("Создать своё упражнение"), systemImage: "plus") }.listRowBackground(T.surface).accessibilityIdentifier("pick-create")
                }
                if !similar.isEmpty {
                    Section(tr("Похожие")) { ForEach(similar) { pickRow($0) } }
                    Section(tr("Все упражнения")) { ForEach(shown) { pickRow($0) } }
                } else {
                    ForEach(shown) { pickRow($0) }
                }
            }
            .accessibilityIdentifier("exercise-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: tr("Найти упражнение"))
            .navigationTitle(tr("Упражнение")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(tr("Закрыть")) { dismiss() } }
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red) } }
            .sheet(isPresented: $creating) { NewExerciseView(name: query) { Task { all = (try? await API.shared.exercises()) ?? all } } }
            .task { do { all = try await API.shared.exercises() } catch { self.error = loadText(error) }; place = await PlaceFilter.active() }
        }
    }

    private func pickRow(_ x: ExerciseRow) -> some View {
        Button { onPick(x); dismiss() } label: {
            HStack {
                ExerciseNameLabel(name: x.nameRu, aliases: x.aliases, query: query)
                Spacer()
                Text(x.exerciseType == "TIME" ? tr("на время") : tr("повторы")).font(.caption).foregroundStyle(T.textSecondary)
            }
        }.accessibilityIdentifier("pick-\(x.id)")
        .listRowBackground(T.surface)
    }

    private func chip(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? T.accent : T.surface, in: Capsule()).foregroundStyle(on ? T.onAccent : T.textSecondary)
        }.buttonStyle(.plain)
    }
}
