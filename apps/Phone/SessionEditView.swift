import SwiftUI
import TurnikEngine

// Правка сделанной тренировки: шапка (когда закончил, минуты, калории), упражнения по кругам — тот же DoneRoundsView,
// что и на экране тренировки (сохраняется сразу), и удаление всей записи.

struct SessionEditView: View {
    let row: HistoryRow
    var onChanged: () -> Void
    var onDeleted: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var finished: Date
    @State private var minutes: String
    @State private var kcal: String
    @State private var kcalByHand = false      // калории вписал человек — сами больше не меняются
    @State private var kcalShown = ""
    @State private var savedHead = ""
    @State private var askClose = false
    @State private var pool: [ExerciseItem] = []
    @State private var confirmDelete = false
    @State private var busy = false
    @State private var error = ""

    init(row: HistoryRow, onChanged: @escaping () -> Void, onDeleted: @escaping () -> Void) {
        self.row = row; self.onChanged = onChanged; self.onDeleted = onDeleted
        _finished = State(initialValue: row.startedAt.addingTimeInterval(Double(row.durationSec)))
        _minutes = State(initialValue: String((row.durationSec + 30) / 60))
        _kcal = State(initialValue: row.kcal.map(String.init) ?? "")
    }

    private var head: String { "\(finished.timeIntervalSince1970)|\(minutes)|\(kcal)" }
    private var changed: Bool { head != savedHead }

    var body: some View {
        NavigationStack {
            Form {
                if !error.isEmpty { Section { Text(error).foregroundStyle(.red).font(.footnote).accessibilityIdentifier("se-error") } }
                Section(tr("Когда закончил")) {
                    DatePicker("", selection: $finished).labelsHidden().accessibilityIdentifier("se-when")
                    HStack { Text(tr("Минут")); Spacer(); TextField("", text: $minutes).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90).accessibilityIdentifier("se-min") }
                    HStack { Text(tr("Ккал")); Spacer(); TextField("", text: $kcal).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 90).accessibilityIdentifier("se-kcal") }
                }
                Section {
                    // Отдельным экраном, а не строкой этой формы: окно упражнения, открытое из строки формы, не принимало нажатий.
                    NavigationLink(tr("Упражнения")) {
                        ScrollView { DoneRoundsView(row: row, onChanged: onChanged).padding(16) }
                            .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Упражнения")).navigationBarTitleDisplayMode(.inline)
                    }.accessibilityIdentifier("se-exercises")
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
            .confirmationDialog(tr("Удалить эту тренировку целиком?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Удалить"), role: .destructive) { Task { if await call("DELETE", nil, reload: false) != nil { onDeleted() } } }
            }
            .onAppear { if savedHead.isEmpty { savedHead = head; kcalShown = kcal } }
            .onChange(of: kcal) { _, v in if v != kcalShown { kcalByHand = true } }
            .onChange(of: minutes) { _, _ in recount() }
            // Поправили круг — сервер уже хранит новые калории: «Сохранить» шапки не должно вернуть старые.
            .onChange(of: row.kcal) { _, v in
                guard !kcalByHand else { return }
                kcalShown = v.map(String.init) ?? ""; kcal = kcalShown
                savedHead = savedHead.split(separator: "|", omittingEmptySubsequences: false).dropLast().joined(separator: "|") + "|" + kcalShown
            }
            .task { await loadPool() }
        }
    }

    private func loadPool() async {
        if pool.isEmpty { pool = await API.shared.exerciseCatalogCached() }
    }

    private var energy: [DoneExercise] {
        row.exercises.filter { !($0.skipped ?? false) }.map { x in
            let e = pool.first { $0.id == x.exerciseId }
            let timed = e?.exerciseType == "TIME"
            let done = x.reps.indices.filter { x.reps[$0] > 0 || ($0 < (x.seconds?.count ?? 0) && x.seconds![$0] > 0) }
            return DoneExercise(name: x.name, muscle: e?.muscleGroupPrimary, isTime: timed,
                                amounts: done.map { x.reps[$0] > 0 ? x.reps[$0] : x.seconds![$0] }, weights: done.map { $0 < x.weights.count ? x.weights[$0] : 0 })
        }
    }
    /// Изменились минуты — калории пересчитываются сразу, на глазах. Вписанное человеком не трогаем.
    private func recount() {
        guard !kcalByHand, !savedHead.isEmpty, !pool.isEmpty else { return }
        let was = (row.durationSec + 30) / 60, now = Int(minutes) ?? was
        let v = now == was ? row.kcal
            : Model.bodyProfile.kcalAfterEdit(recorded: row.kcal, before: energy, after: energy, secondsBefore: row.durationSec, secondsAfter: now * 60)
        kcalShown = v.map(String.init) ?? ""; kcal = kcalShown
    }

    /// Вся запись уходит одним запросом: либо сохранилось всё, либо ничего. Не вышло — окно остаётся, введённое тоже.
    private func saveAll() async {
        let list: [[String: Any]] = row.exercises.map { x in   // упражнения правятся по кругам на самом экране тренировки
            var d: [String: Any] = ["name": x.name, "reps": x.reps, "skipped": x.skipped ?? false, "weights": x.weights.contains { $0 > 0 } ? x.weights : []]
            if let e = x.exerciseId { d["exerciseId"] = e }
            if let s = x.seconds, !s.isEmpty, s.count == x.reps.count { d["seconds"] = s }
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
