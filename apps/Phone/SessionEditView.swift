import SwiftUI
import TurnikEngine

// Правка сделанной тренировки: шапка (когда закончил, минуты, калории) и строки упражнений
// (повторы или секунды по подходам, вес, «пропущено», замена, удаление), добавление упражнения, удаление всей записи.

struct SessionEditView: View {
    let row: HistoryRow
    var onChanged: () -> Void
    var onDeleted: () -> Void
    @Environment(\.dismiss) private var dismiss

    private struct Line: Identifiable, Equatable {
        let id: String
        var exerciseId: String?, name: String, reps: String, kg: String, skipped: Bool
        var weights: [Double] = [], seconds: [Int] = []   // как записано: уходят обратно, если числа не трогали
    }
    @State private var finished: Date
    @State private var minutes: String
    @State private var kcal: String
    @State private var lines: [Line]
    @State private var saved: [Line]          // как на сервере
    @State private var kcalByHand = false      // калории вписал человек — сами больше не меняются
    @State private var kcalShown = ""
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
            // Вес одинаковый во всех подходах — одно число, разный — по подходам.
            let kg = x.weights.map { $0.rounded() == $0 ? String(Int($0)) : String($0) }
            return Line(id: id, exerciseId: x.exerciseId, name: x.name, reps: x.reps.map(String.init).joined(separator: " "),
                        kg: (x.weights.max() ?? 0) <= 0 ? "" : Set(kg).count == 1 ? kg[0] : kg.joined(separator: " "),
                        skipped: x.skipped ?? false, weights: x.weights, seconds: x.seconds ?? [])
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
                        TextField(tr("вес, кг: один на все подходы или по подходам"), text: line(l, \.kg)).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("se-kg-\(i)")
                        Toggle(tr("пропущено"), isOn: line(l, \.skipped)).accessibilityIdentifier("se-skip-\(i)")
                        if lines.count > 1 {
                            HStack {
                                Button { move(l, -1) } label: { Label(tr("Выше"), systemImage: "arrow.up") }.disabled(i == 0).accessibilityIdentifier("se-up-\(i)")
                                Spacer()
                                Button { move(l, 1) } label: { Label(tr("Ниже"), systemImage: "arrow.down") }.disabled(i == lines.count - 1).accessibilityIdentifier("se-down-\(i)")
                            }.buttonStyle(.borderless)
                        }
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
                Button(tr("Убрать"), role: .destructive) { lines.removeAll { $0.id == l.id } }.accessibilityIdentifier("se-delete-ok")
                Button(tr("Отмена"), role: .cancel) {}
            } message: { l in Text(l.name) }
            .confirmationDialog(tr("Удалить эту тренировку целиком?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) { Task { if await call("DELETE", nil, reload: false) != nil { onDeleted() } } }
            }
            .sheet(isPresented: Binding(get: { pickFor != nil }, set: { if !$0 { pickFor = nil } })) { picker }
            .onAppear { if savedHead.isEmpty { savedHead = head; kcalShown = kcal } }
            .onChange(of: kcal) { _, v in if v != kcalShown { kcalByHand = true } }
            .onChange(of: lines) { _, _ in recount() }
            .onChange(of: minutes) { _, _ in recount() }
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
                Button { let target = pickFor ?? ""; pickFor = nil; choose(e, target) } label: { ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: query) }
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

    private func move(_ l: Line, _ d: Int) {
        guard let i = lines.firstIndex(where: { $0.id == l.id }), lines.indices.contains(i + d) else { return }
        lines.swapAt(i, i + d)
    }

    private func kilos(_ l: Line) -> [Double] {
        let n = nums(l.reps).count
        let v = l.kg.split(separator: " ").compactMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
        guard let last = v.last, v.contains(where: { $0 > 0 }) else { return [] }
        return (0..<n).map { v.count == 1 ? v[0] : $0 < v.count ? v[$0] : last }   // подходов стало больше — вес последнего
    }
    private func energy(_ ls: [Line]) -> [DoneExercise] {
        ls.filter { !$0.skipped }.map { l in
            let e = pool.first { $0.id == l.exerciseId }
            return DoneExercise(name: l.name, muscle: e?.muscleGroupPrimary, isTime: e?.exerciseType == "TIME", amounts: nums(l.reps), weights: kilos(l))
        }
    }
    /// Изменилось сделанное или время — калории пересчитываются сразу, на глазах. Вписанное человеком не трогаем.
    private func recount() {
        guard !kcalByHand, !savedHead.isEmpty, !pool.isEmpty || lines == saved else { return }
        let was = (row.durationSec + 30) / 60, now = Int(minutes) ?? was
        let v = lines == saved && now == was ? row.kcal
            : Model.bodyProfile.kcalAfterEdit(recorded: row.kcal, before: energy(saved), after: energy(lines), secondsBefore: row.durationSec, secondsAfter: now == was ? row.durationSec : now * 60)
        kcalShown = v.map(String.init) ?? ""; kcal = kcalShown
    }

    /// Вся запись уходит одним запросом: либо сохранилось всё, либо ничего. Не вышло — окно остаётся, введённое тоже.
    private func saveAll() async {
        let list: [[String: Any]] = lines.map { l in
            let r = nums(l.reps)
            var d: [String: Any] = ["name": l.name, "reps": r, "skipped": l.skipped, "weights": kilos(l)]
            if let e = l.exerciseId { d["exerciseId"] = e }
            if saved.first(where: { $0.id == l.id })?.reps == l.reps, l.seconds.count == r.count, !l.seconds.isEmpty { d["seconds"] = l.seconds }
            return d
        }
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let same = Int(minutes) == (row.durationSec + 30) / 60   // минуты не трогали — секунды остаются точными
        var b: [String: Any] = ["finishedAt": iso.string(from: finished), "durationSec": same ? row.durationSec : (Int(minutes) ?? 0) * 60, "exercises": list]
        if let k = Int(kcal) { b["kcal"] = k }
        guard await call("PUT", b) != nil else { return }
        NotificationCenter.default.post(name: .turnikHistoryChanged, object: nil)
        dismiss()
    }
    private func choose(_ e: ExerciseItem, _ target: String) {
        if target.isEmpty {
            let r = nums(addReps).isEmpty ? [10] : nums(addReps)
            lines.append(Line(id: "new-\(UUID().uuidString)", exerciseId: e.id, name: e.nameRu, reps: r.map(String.init).joined(separator: " "), kg: "", skipped: false))
        } else if let i = lines.firstIndex(where: { $0.id == target }) {
            lines[i].exerciseId = e.id; lines[i].name = e.nameRu; lines[i].seconds = []
        }
    }

    /// Запрос правки; запись у родителя обновляется, экран остаётся открытым. nil — не сохранилось.
    @discardableResult
    private func call(_ method: String, _ body: [String: Any]?, reload: Bool = true) async -> Data? {
        busy = true; error = ""; defer { busy = false }
        do {
            let d = try await API.shared.send(method, "v1/sessions/\(row.id)", body: body.flatMap { try? JSONSerialization.data(withJSONObject: $0) })
            if reload { onChanged() }
            return d
        } catch { self.error = tr("Не получилось сохранить") + ": " + errorText(error); return nil }
    }
}
