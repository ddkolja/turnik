import SwiftUI

// Создание и правка своей тренировки: название, круги и отдых, строки по частям (разминка / основная / заминка),
// выбор упражнения из каталога. Правила проверки — на сервере (internal/catalog/workouts.go), здесь только удобство.

struct ExerciseRow: Decodable, Identifiable, Hashable {
    let id: String
    let nameRu: String
    let category: String
    let muscleGroupPrimary: String
    let difficulty: Int
    let exerciseType: String
    let defaultReps: Int?
    let defaultSets: Int?
    let defaultDurationSec: Int?
    let nameEn: String?
    let perSide: Bool?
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

    init(workoutId: String? = nil) { self.workoutId = workoutId }

    func load() async {
        guard let id = workoutId else { return }
        do {
            let d = try await API.shared.workout(id: id)
            format = d.format ?? "CIRCUIT"
            name = d.name; cycles = d.cycles; cycleRest = d.cycleRestSec; between = d.restBetweenExerciseSec
            items = d.items.map { DraftItem(exerciseId: $0.exerciseId, name: $0.nameRu, type: $0.exerciseType, phase: $0.phase,
                                            sets: $0.sets ?? 1, reps: $0.reps ?? 10, duration: $0.durationSec ?? 30, rest: $0.restSec ?? between) }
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
            if let id = workoutId { try await API.shared.updateWorkout(id: id, body: b) } else { try await API.shared.createWorkout(body: b) }
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
}

struct WorkoutEditor: View {
    @StateObject private var e: EditorModel
    @Environment(\.dismiss) private var dismiss
    var onSaved: () -> Void
    @State private var picking: String?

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
                    Stepper(tf("Кругов: %@", e.cycles), value: $e.cycles, in: 1...20).accessibilityIdentifier("editor-cycles")
                    Stepper(tf("Отдых между кругами: %@ с", e.cycleRest), value: $e.cycleRest, in: 0...600, step: 5)
                    Stepper(tf("Отдых между упражнениями: %@ с", e.between), value: $e.between, in: 0...600, step: 5)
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
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { dismiss() }.accessibilityIdentifier("editor-cancel") }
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
                Stepper(tf("Время: %@ с", it.wrappedValue.duration), value: it.duration, in: 1...3600, step: 5).font(.subheadline)
            } else {
                Stepper(tf("Повторов: %@", it.wrappedValue.reps), value: it.reps, in: 1...999).font(.subheadline)
            }
            if it.wrappedValue.phase == "MAIN" {
                Stepper(tf("Подходов: %@", it.wrappedValue.sets), value: it.sets, in: 1...20).font(.subheadline)
                Stepper(tf("Отдых: %@ с", it.wrappedValue.rest), value: it.rest, in: 0...600, step: 5).font(.subheadline)
            }
        }.padding(.vertical, 2)
    }
}

struct ExercisePicker: View {
    var onPick: (ExerciseRow) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var all: [ExerciseRow] = []
    @State private var query = ""
    @State private var category = ""
    @State private var error = ""

    private var categories: [String] { Array(Set(all.map(\.category))).sorted() }
    private var shown: [ExerciseRow] {
        all.filter { (category.isEmpty || $0.category == category) && (query.isEmpty || $0.nameRu.localizedCaseInsensitiveContains(query)) }
    }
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
                ForEach(shown) { x in
                    Button { onPick(x); dismiss() } label: {
                        HStack {
                            Text(x.nameRu).foregroundStyle(T.text)
                            Spacer()
                            Text(x.exerciseType == "TIME" ? tr("на время") : tr("повторы")).font(.caption).foregroundStyle(T.textSecondary)
                        }
                    }.accessibilityIdentifier("pick-\(x.id)")
                    .listRowBackground(T.surface)
                }
            }
            .accessibilityIdentifier("exercise-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: tr("Найти упражнение"))
            .navigationTitle(tr("Упражнение")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(tr("Закрыть")) { dismiss() } }
            .overlay { if !error.isEmpty { Text(error).foregroundStyle(.red) } }
            .task { do { all = try await API.shared.exercises() } catch { self.error = error.localizedDescription } }
        }
    }

    private func chip(_ t: String, _ on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? T.accent : T.surface, in: Capsule()).foregroundStyle(on ? .white : T.textSecondary)
        }.buttonStyle(.plain)
    }
}
