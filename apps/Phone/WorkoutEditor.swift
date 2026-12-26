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
    var similar: SimilarExercise { SimilarExercise(id: id, muscle: muscleGroupPrimary, type: exerciseType, difficulty: difficulty, variantGroup: variantGroup, equipment: equipment ?? []) }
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
    /// «По подходам» правится одним числом; подходы подбираются под него.
    var volume: Int {
        get { sets * reps }
        set { if newValue % reps == 0, newValue / reps <= 100 { sets = max(1, newValue / reps) } else { sets = 1; reps = max(1, newValue) } }
    }
}

@MainActor
final class EditorModel: ObservableObject {
    let workoutId: String?
    @Published var name = ""
    @Published var cycles = 1
    @Published var cycleRest = 90
    @Published var between = 60
    @Published var format = "CIRCUIT"
    @Published var items: [DraftItem] = []
    @Published var error = ""
    @Published var busy = false

    init(workoutId: String? = nil) { self.workoutId = workoutId; original = snapshot }

    /// Есть ли что терять при «Отмена».
    private var original = ""
    private var snapshot: String { "\(name)|\(cycles)|\(cycleRest)|\(between)|\(format)|\(items)" }
    var changed: Bool { snapshot != original }

    func load() async {
        guard let id = workoutId else { return }
        do {
            let d = try await API.shared.workout(id: id)
            format = d.format ?? "CIRCUIT"
            name = d.name; cycles = d.cycles; cycleRest = d.cycleRestSec; between = d.restBetweenExerciseSec
            let rest = d.items.filter { $0.phase != "MAIN" }.map { DraftItem(exerciseId: $0.exerciseId, name: $0.nameRu, type: $0.exerciseType, phase: $0.phase,
                                            sets: $0.sets ?? 1, reps: $0.reps ?? 10, duration: $0.durationSec ?? 30, rest: $0.restSec ?? between) }
            // Правим то, что человек видит на карточке, — со своими числами, а не записанное когда-то.
            await CardDrafts.send(id)
            var c = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: id))
            CardDrafts.read(id)?.apply(to: &c)
            format = c.format ?? "CIRCUIT"; cycles = c.cycles; cycleRest = c.cycleRestSec
            let main = c.main.map { i -> DraftItem in
                var x = DraftItem(exerciseId: i.exercise.id, name: i.exercise.nameRu, type: i.isTime ? "TIME" : "REPS", phase: "MAIN",
                                  sets: i.sets ?? 1, reps: max(1, i.reps ?? 10), duration: i.durationSec ?? 30, rest: i.restSec ?? between)
                if format == "SETS_REPS" { if i.isTime { x.sets = min(100, x.sets * cycles) } else { x.volume = i.total(cycles: cycles) } }
                x.weightKg = i.weightKg; x.amrap = i.amrap
                return x
            }
            if format == "SETS_REPS" { cycles = 1 }
            items = rest.filter { $0.phase == "WARMUP" } + main + rest.filter { $0.phase != "WARMUP" }
            original = snapshot
        } catch { self.error = error.localizedDescription }
    }

    func add(_ e: ExerciseRow, phase: String) {
        var it = DraftItem(exerciseId: e.id, name: e.nameRu, type: e.exerciseType, phase: phase)
        it.reps = max(1, e.defaultReps ?? 10); it.duration = max(1, e.defaultDurationSec ?? 30)
        it.sets = phase == "MAIN" ? max(1, e.defaultSets ?? 3) : 1
        it.rest = between
        items.append(it)
    }

    var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && items.contains { $0.phase == "MAIN" } && !busy }

    func body() throws -> Data {
        let rows: [[String: Any]] = items.map { i in
            var d: [String: Any] = ["exerciseId": i.exerciseId, "phase": i.phase, "sets": i.sets]
            if i.type == "TIME" { d["durationSec"] = i.duration } else { d["reps"] = i.reps }
            if i.phase == "MAIN" { d["restSec"] = i.rest }
            return d
        }
        return try JSONSerialization.data(withJSONObject: ["name": name, "cycles": cycles, "cycleRestSec": cycleRest,
                                                            "restBetweenExerciseSec": between, "format": format, "items": rows])
    }

    func save() async -> Bool {
        busy = true; defer { busy = false }
        do {
            let b = try body()
            if let id = workoutId {
                try await API.shared.updateWorkout(id: id, body: b)
                CardDrafts.drop(id)
                let main = items.filter { $0.phase == "MAIN" }
                if main.contains(where: { $0.weightKg != nil || $0.amrap != nil }) {   // вес и «на максимум» хранит только своя версия
                    CardDrafts.write(id, CardDraft(cycles: cycles, main: main.map {
                        CardItem(id: $0.id.uuidString, exercise: .init(id: $0.exerciseId, nameRu: $0.name, nameEn: nil, exerciseType: $0.type), sets: $0.sets,
                                 reps: $0.type == "TIME" ? nil : $0.reps, durationSec: $0.type == "TIME" ? $0.duration : nil, restSec: $0.rest, weightKg: $0.weightKg, amrap: $0.amrap)
                    }))
                    _ = await CardDrafts.send(id)
                }
                NotificationCenter.default.post(name: .turnikVersionSaved, object: nil)
            } else { try await API.shared.createWorkout(body: b) }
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
                    Picker(tr("Формат"), selection: $e.format) {
                        ForEach(["CIRCUIT", "SETS_REPS", "MAX_REPS", "FOR_TIME", "AMRAP", "EMOM", "TABATA"], id: \.self) { Text(ExLabels.formats[$0] ?? $0).tag($0) }
                    }.accessibilityIdentifier("editor-format")
                    if e.format != "SETS_REPS" {   // в «подходах» кругов и отдыха по таймеру нет
                    Stepper(tf("Кругов: %@", e.cycles), value: $e.cycles, in: 1...100).accessibilityIdentifier("editor-cycles")
                    SecondsField(title: tr("Отдых между кругами"), value: $e.cycleRest, step: 10, id: "editor-cycle-rest")
                    SecondsField(title: tr("Отдых между упражнениями"), value: $e.between, id: "editor-between")
                    RestPresets(values: [0, 15, 30, 45, 60, 90], current: nil, idPrefix: "editor-all") { v in
                        e.between = v
                        for i in e.items.indices where e.items[i].phase == "MAIN" { e.items[i].rest = v }
                    }
                    Text(tr("Кнопки выше ставят отдых между упражнениями и у всех упражнений сразу; у каждого его можно поменять отдельно.")).font(.caption).foregroundStyle(T.textSecondary)
                    }
                }
                ForEach(phases, id: \.0) { code, title in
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
                ExercisePicker { e.add($0, phase: p.phase) }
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
            if it.wrappedValue.type == "TIME" {
                SecondsField(title: tr("Время"), value: it.duration, range: 1...3600, live: true, id: "ex-duration")
            } else if it.wrappedValue.phase == "MAIN", e.format == "SETS_REPS" {
                SecondsField(title: tr("Всего повторов"), value: it.volume, range: 1...10000, step: 10, unit: "", live: true, id: "ex-volume")
            } else {
                SecondsField(title: tr("Повторы"), value: it.reps, range: 1...10000, step: 1, unit: "", live: true, id: "ex-reps")
            }
            if it.wrappedValue.phase == "MAIN" {
                if e.format != "SETS_REPS" || it.wrappedValue.type == "TIME" { Stepper(tf("Подходов: %@", it.wrappedValue.sets), value: it.sets, in: 1...100).font(.subheadline) }
                if e.format != "SETS_REPS" { SecondsField(title: tr("Отдых после"), value: it.rest, live: true, id: "ex-rest") }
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
            .task { do { all = try await API.shared.exercises() } catch { self.error = error.localizedDescription }; place = await PlaceFilter.active() }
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
