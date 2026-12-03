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
    @Published var items: [DraftItem] = []
    @Published var error = ""
    @Published var busy = false

    init(workoutId: String? = nil) { self.workoutId = workoutId }

    func load() async {
        guard let id = workoutId else { return }
        do {
            let d = try await API.shared.workout(id: id)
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
                                                            "restBetweenExerciseSec": between, "items": rows])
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

    private let phases = [("WARMUP", "Разминка"), ("MAIN", "Основная часть"), ("COOLDOWN", "Заминка")]

    var body: some View {
        NavigationStack {
            Form {
                Section("Название") {
                    TextField("Например, «Утро на турнике»", text: $e.name).accessibilityIdentifier("editor-name")
                }
                Section("Параметры") {
                    Stepper("Кругов: \(e.cycles)", value: $e.cycles, in: 1...20).accessibilityIdentifier("editor-cycles")
                    Stepper("Отдых между кругами: \(e.cycleRest) с", value: $e.cycleRest, in: 0...600, step: 5)
                    Stepper("Отдых между упражнениями: \(e.between) с", value: $e.between, in: 0...600, step: 5)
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
                        Button { picking = code } label: { Label("Добавить упражнение", systemImage: "plus.circle.fill") }
                            .accessibilityIdentifier("editor-add-\(code)")
                    }
                }
                if !e.error.isEmpty { Section { Text(e.error).foregroundStyle(.red).accessibilityIdentifier("editor-error") } }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(e.workoutId == nil ? "Новая тренировка" : "Правка").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() }.accessibilityIdentifier("editor-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button(e.busy ? "…" : "Сохранить") { Task { if await e.save() { onSaved(); dismiss() } } }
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

    private struct Pick: Identifiable { let phase: String; var id: String { phase } }

    @ViewBuilder private func row(_ it: Binding<DraftItem>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(it.wrappedValue.name).font(.system(size: 15, weight: .semibold))
            if it.wrappedValue.type == "TIME" {
                Stepper("Время: \(it.wrappedValue.duration) с", value: it.duration, in: 1...3600, step: 5).font(.subheadline)
            } else {
                Stepper("Повторов: \(it.wrappedValue.reps)", value: it.reps, in: 1...999).font(.subheadline)
            }
            if it.wrappedValue.phase == "MAIN" {
                Stepper("Подходов: \(it.wrappedValue.sets)", value: it.sets, in: 1...20).font(.subheadline)
                Stepper("Отдых: \(it.wrappedValue.rest) с", value: it.rest, in: 0...600, step: 5).font(.subheadline)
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
        ["STRENGTH": "Сила", "CARDIO": "Кардио", "FLEXIBILITY": "Гибкость", "BALANCE": "Баланс", "WARMUP": "Разминка",
         "COOLDOWN": "Заминка", "BREATHING": "Дыхание", "VOCAL": "Голос", "EYES": "Глаза"][c] ?? c
    }

    var body: some View {
        NavigationStack {
            List {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Все", category.isEmpty) { category = "" }
                        ForEach(categories, id: \.self) { c in chip(Self.categoryName(c), category == c) { category = c } }
                    }
                }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                ForEach(shown) { x in
                    Button { onPick(x); dismiss() } label: {
                        HStack {
                            Text(x.nameRu).foregroundStyle(.white)
                            Spacer()
                            Text(x.exerciseType == "TIME" ? "на время" : "повторы").font(.caption).foregroundStyle(T.textSecondary)
                        }
                    }.accessibilityIdentifier("pick-\(x.id)")
                    .listRowBackground(T.surface)
                }
            }
            .accessibilityIdentifier("exercise-list")
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: "Найти упражнение")
            .navigationTitle("Упражнение").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Закрыть") { dismiss() } }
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
