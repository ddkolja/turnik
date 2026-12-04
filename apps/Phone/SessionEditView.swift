import SwiftUI

// Правка сделанной тренировки: шапка (когда закончил, минуты, калории) и строки упражнений
// (повторы или секунды по подходам, вес, «пропущено», замена, удаление), добавление упражнения, удаление всей записи.

struct SessionEditView: View {
    let row: HistoryRow
    var onChanged: () -> Void
    var onDeleted: () -> Void
    @Environment(\.dismiss) private var dismiss

    private struct Line: Identifiable { let id: String; var name: String; var reps: String; var kg: String; var skipped: Bool }
    @State private var finished: Date
    @State private var minutes: String
    @State private var kcal: String
    @State private var lines: [Line]
    @State private var pool: [ExerciseItem] = []
    @State private var pickFor: String?       // id строки для замены; "" — добавление
    @State private var query = ""
    @State private var addReps = "10"
    @State private var confirmDelete = false
    @State private var busy = false
    @State private var error = ""

    init(row: HistoryRow, onChanged: @escaping () -> Void, onDeleted: @escaping () -> Void) {
        self.row = row; self.onChanged = onChanged; self.onDeleted = onDeleted
        _finished = State(initialValue: row.startedAt.addingTimeInterval(Double(row.durationSec)))
        _minutes = State(initialValue: String((row.durationSec + 30) / 60))
        _kcal = State(initialValue: row.kcal.map(String.init) ?? "")
        _lines = State(initialValue: row.exercises.compactMap { x in
            guard let id = x.id else { return nil }
            let top = x.weights.max() ?? 0
            return Line(id: id, name: x.name, reps: x.reps.map(String.init).joined(separator: " "),
                        kg: top > 0 ? (top.rounded() == top ? String(Int(top)) : String(top)) : "", skipped: x.skipped ?? false)
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Когда закончил")) {
                    DatePicker("", selection: $finished).labelsHidden().accessibilityIdentifier("se-when")
                    HStack { Text(tr("Минут")); Spacer(); TextField("", text: $minutes).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90).accessibilityIdentifier("se-min") }
                    HStack { Text(tr("Ккал")); Spacer(); TextField("", text: $kcal).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90).accessibilityIdentifier("se-kcal") }
                    Button(tr("Сохранить")) { Task { await saveHead() } }.disabled(busy).accessibilityIdentifier("se-save-head")
                }
                ForEach(Array(lines.enumerated()), id: \.element.id) { i, l in
                    Section(l.name) {
                        TextField(tr("повторы / секунды по подходам: 12 10 8"), text: $lines[i].reps).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("se-reps-\(i)")
                        TextField(tr("вес, кг (на все подходы)"), text: $lines[i].kg).keyboardType(.decimalPad).accessibilityIdentifier("se-kg-\(i)")
                        Toggle(tr("пропущено"), isOn: $lines[i].skipped).accessibilityIdentifier("se-skip-\(i)")
                        Button(tr("Сохранить")) { Task { await saveLine(l) } }.disabled(busy).accessibilityIdentifier("se-save-\(i)")
                        Button(tr("Заменить")) { pickFor = l.id }.accessibilityIdentifier("se-replace-\(i)")
                        Button(tr("Убрать"), role: .destructive) { Task { await call("DELETE", "/exercises/\(l.id)", nil) } }.accessibilityIdentifier("se-delete-\(i)")
                    }
                }
                Section(tr("Добавить упражнение")) {
                    TextField(tr("повторы: 12 10 8"), text: $addReps).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("se-add-reps")
                    Button(tr("Выбрать…")) { pickFor = "" }.accessibilityIdentifier("se-add")
                }
                Section {
                    Button(tr("Удалить тренировку"), role: .destructive) { confirmDelete = true }.accessibilityIdentifier("se-delete-session")
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Править запись")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(tr("Закрыть")) { dismiss() }.accessibilityIdentifier("se-close") } }
            .confirmationDialog(tr("Удалить эту тренировку целиком?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) { Task { if await call("DELETE", "", nil, reload: false) { onDeleted() } } }
            }
            .sheet(isPresented: Binding(get: { pickFor != nil }, set: { if !$0 { pickFor = nil } })) { picker }
            .task { await loadPool() }
        }
    }

    private var picker: some View {
        NavigationStack {
            List(filtered) { e in
                Button { let target = pickFor ?? ""; pickFor = nil; Task { await choose(e, target) } } label: { Text(e.nameRu).foregroundStyle(T.text) }
                    .listRowBackground(T.surface).accessibilityIdentifier("se-ex-\(e.id)")
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: tr("Найти упражнение…"))
            .navigationTitle(tr("Выбрать упражнение")).navigationBarTitleDisplayMode(.inline)
            .overlay { if filtered.isEmpty { Text(tr("Ничего не найдено")).foregroundStyle(T.textSecondary) } }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { pickFor = nil } } }
        }
    }
    private var filtered: [ExerciseItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return pool.filter { q.isEmpty || $0.nameRu.lowercased().contains(q) }.prefix(120).map { $0 }
    }
    private func loadPool() async {
        guard pool.isEmpty else { return }
        pool = ((try? await API.shared.exerciseCatalog()) ?? []).filter { !["BREATHING", "VOCAL", "EYES"].contains($0.category) }.sorted { $0.nameRu < $1.nameRu }
    }

    private func nums(_ s: String) -> [Int] { s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }

    private func saveHead() async {
        var b: [String: Any] = [:]
        if let m = Int(minutes), m >= 0 { b["durationSec"] = m * 60 }
        if let k = Int(kcal), k >= 0 { b["kcal"] = k }
        b["finishedAt"] = ISO8601DateFormatter().string(from: finished)
        await call("PATCH", "", b)
    }
    private func saveLine(_ l: Line) async {
        let r = nums(l.reps), w = Double(l.kg.replacingOccurrences(of: ",", with: ".")) ?? 0
        await call("PATCH", "/exercises/\(l.id)", ["reps": r, "weights": w > 0 ? r.map { _ in w } : [Double](), "skipped": l.skipped])
    }
    private func choose(_ e: ExerciseItem, _ target: String) async {
        if target.isEmpty {
            let r = nums(addReps)
            await call("POST", "/exercises", ["exerciseId": e.id, "reps": r.isEmpty ? [10] : r])
        } else {
            await call("PATCH", "/exercises/\(target)", ["exerciseId": e.id])
        }
    }

    /// Запрос правки; при успехе записи обновляются у родителя, экран закрывается.
    @discardableResult
    private func call(_ method: String, _ path: String, _ body: [String: Any]?, reload: Bool = true) async -> Bool {
        busy = true; error = ""; defer { busy = false }
        do {
            _ = try await API.shared.send(method, "v1/sessions/\(row.id)\(path)", body: body.flatMap { try? JSONSerialization.data(withJSONObject: $0) })
            if reload { onChanged(); dismiss() }
            return true
        } catch { self.error = tr("Не получилось сохранить"); return false }
    }
}
