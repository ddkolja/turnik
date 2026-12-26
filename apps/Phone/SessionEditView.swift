import SwiftUI

// Правка сделанной тренировки: шапка (когда закончил, минуты, калории) и строки упражнений
// (повторы или секунды по подходам, вес, «пропущено», замена, удаление), добавление упражнения, удаление всей записи.

struct SessionEditView: View {
    let row: HistoryRow
    var onChanged: () -> Void
    var onDeleted: () -> Void
    @Environment(\.dismiss) private var dismiss

    private struct Line: Identifiable, Equatable { let id: String; var name: String; var reps: String; var kg: String; var skipped: Bool }
    @State private var finished: Date
    @State private var minutes: String
    @State private var kcal: String
    @State private var lines: [Line]
    @State private var saved: [Line]          // что уже на сервере
    @State private var savedHead = ""
    @State private var askClose = false
    @State private var removing: Line?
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
        let ls = row.exercises.compactMap { x -> Line? in
            guard let id = x.id else { return nil }
            let top = x.weights.max() ?? 0
            return Line(id: id, name: x.name, reps: x.reps.map(String.init).joined(separator: " "),
                        kg: top > 0 ? (top.rounded() == top ? String(Int(top)) : String(top)) : "", skipped: x.skipped ?? false)
        }
        _lines = State(initialValue: ls); _saved = State(initialValue: ls)
    }

    private var head: String { "\(finished.timeIntervalSince1970)|\(minutes)|\(kcal)" }
    private var changed: Bool { lines != saved || head != savedHead }

    var body: some View {
        NavigationStack {
            Form {
                if !error.isEmpty { Section { Text(error).foregroundStyle(.red).font(.footnote).accessibilityIdentifier("se-error") } }
                Section(tr("Когда закончил")) {
                    DatePicker("", selection: $finished).labelsHidden().accessibilityIdentifier("se-when")
                    HStack { Text(tr("Минут")); Spacer(); TextField("", text: $minutes).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90).accessibilityIdentifier("se-min") }
                    HStack { Text(tr("Ккал")); Spacer(); TextField("", text: $kcal).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90).accessibilityIdentifier("se-kcal") }
                }
                ForEach(Array(lines.enumerated()), id: \.element.id) { i, l in
                    Section(l.name) {
                        TextField(tr("повторы / секунды по подходам: 12 10 8"), text: line(l, \.reps)).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("se-reps-\(i)")
                        TextField(tr("вес, кг (на все подходы)"), text: line(l, \.kg)).keyboardType(.decimalPad).accessibilityIdentifier("se-kg-\(i)")
                        Toggle(tr("пропущено"), isOn: line(l, \.skipped)).accessibilityIdentifier("se-skip-\(i)")
                        Button(tr("Заменить")) { pickFor = l.id }.accessibilityIdentifier("se-replace-\(i)")
                        Button(tr("Убрать"), role: .destructive) { removing = l }.accessibilityIdentifier("se-delete-\(i)")
                    }
                }
                Section(tr("Добавить упражнение")) {
                    TextField(tr("повторы: 12 10 8"), text: $addReps).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("se-add-reps")
                    Button(tr("Выбрать…")) { pickFor = "" }.accessibilityIdentifier("se-add")
                }
                Section {
                    Button(tr("Удалить тренировку"), role: .destructive) { confirmDelete = true }.accessibilityIdentifier("se-delete-session")
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Править запись")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Закрыть")) { if changed { askClose = true } else { dismiss() } }.accessibilityIdentifier("se-close") }
                ToolbarItem(placement: .confirmationAction) { Button(busy ? "…" : tr("Сохранить")) { Task { await saveAll() } }.disabled(busy || !changed).accessibilityIdentifier("se-save") }
            }
            .unsavedGuard(changed, ask: $askClose) { dismiss() }
            .confirmationDialog(tr("Убрать упражнение из записи?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { l in
                Button(tr("Убрать"), role: .destructive) { Task { if await call("DELETE", "/exercises/\(l.id)", nil) != nil { lines.removeAll { $0.id == l.id }; saved.removeAll { $0.id == l.id } } } }.accessibilityIdentifier("se-delete-ok")
                Button(tr("Отмена"), role: .cancel) {}
            } message: { l in Text(l.name) }
            .confirmationDialog(tr("Удалить эту тренировку целиком?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) { Task { if await call("DELETE", "", nil, reload: false) != nil { onDeleted() } } }
            }
            .sheet(isPresented: Binding(get: { pickFor != nil }, set: { if !$0 { pickFor = nil } })) { picker }
            .onAppear { if savedHead.isEmpty { savedHead = head } }
            .task { await loadPool() }
        }
    }

    /// Поле строки по её id, а не по номеру: после «Убрать» номера уже нет, а поле ещё читает значение — приложение падало.
    private func line<V>(_ l: Line, _ k: WritableKeyPath<Line, V>) -> Binding<V> {
        Binding(get: { (lines.first { $0.id == l.id } ?? l)[keyPath: k] },
                set: { v in if let i = lines.firstIndex(where: { $0.id == l.id }) { lines[i][keyPath: k] = v } })
    }

    private var picker: some View {
        NavigationStack {
            List(filtered) { e in
                Button { let target = pickFor ?? ""; pickFor = nil; Task { await choose(e, target) } } label: { ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: query) }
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
        Array(pool.matching(query).prefix(query.isEmpty ? pool.count : 120))
    }
    private func loadPool() async {
        guard pool.isEmpty else { return }
        pool = ((try? await API.shared.exerciseCatalog()) ?? []).filter { !["BREATHING", "VOCAL", "EYES"].contains($0.category) }.sorted { $0.nameRu < $1.nameRu }
    }

    private func nums(_ s: String) -> [Int] { s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }

    /// Одна кнопка на всё: уходит только то, что поправлено. Не вышло — окно остаётся, введённое тоже.
    private func saveAll() async {
        if head != savedHead {
            var b: [String: Any] = [:]
            if let m = Int(minutes), m >= 0 { b["durationSec"] = m * 60 }
            if let k = Int(kcal), k >= 0 { b["kcal"] = k }
            b["finishedAt"] = ISO8601DateFormatter().string(from: finished)
            guard await call("PATCH", "", b) != nil else { return }
            savedHead = head
        }
        for l in lines where saved.first(where: { $0.id == l.id }) != l {
            let r = nums(l.reps), w = Double(l.kg.replacingOccurrences(of: ",", with: ".")) ?? 0
            guard await call("PATCH", "/exercises/\(l.id)", ["reps": r, "weights": w > 0 ? r.map { _ in w } : [Double](), "skipped": l.skipped]) != nil else { return }
            if let i = saved.firstIndex(where: { $0.id == l.id }) { saved[i] = l }
        }
        dismiss()
    }
    private func choose(_ e: ExerciseItem, _ target: String) async {
        if target.isEmpty {
            let r = nums(addReps).isEmpty ? [10] : nums(addReps)
            guard let d = await call("POST", "/exercises", ["exerciseId": e.id, "reps": r]),
                  let id = (try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["id"] as? String else { return }
            let l = Line(id: id, name: e.nameRu, reps: r.map(String.init).joined(separator: " "), kg: "", skipped: false)
            lines.append(l); saved.append(l)
        } else if await call("PATCH", "/exercises/\(target)", ["exerciseId": e.id]) != nil {
            for i in lines.indices where lines[i].id == target { lines[i].name = e.nameRu }
            for i in saved.indices where saved[i].id == target { saved[i].name = e.nameRu }
        }
    }

    /// Запрос правки; запись у родителя обновляется, экран остаётся открытым. nil — не сохранилось.
    @discardableResult
    private func call(_ method: String, _ path: String, _ body: [String: Any]?, reload: Bool = true) async -> Data? {
        busy = true; error = ""; defer { busy = false }
        do {
            let d = try await API.shared.send(method, "v1/sessions/\(row.id)\(path)", body: body.flatMap { try? JSONSerialization.data(withJSONObject: $0) })
            if reload { onChanged() }
            return d
        } catch { self.error = tr("Не получилось сохранить") + ": " + errorText(error); return nil }
    }
}
