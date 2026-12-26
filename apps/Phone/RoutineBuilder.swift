import SwiftUI

// Свой набор разминки или заминки (перенос /routines/new): название, упражнения по порядку, секунды на каждое.
// Правила как в старом приложении: не меньше двух упражнений, 5–180 с на упражнение.

struct RoutineDraftItem: Identifiable, Equatable {
    let id = UUID()
    let exerciseId: String
    let name: String
    var durationSec: Int
    var reps: Int?   // считается повторами: времени у него нет
}

extension API {
    /// Свои наборы одного вида (WARMUP или COOLDOWN).
    func ownRoutines(type: String) async throws -> [RoutineRow] {
        try JSONDecoder().decode([RoutineRow].self, from: try await get("v1/routines/own/\(type.lowercased())"))
    }
    func createRoutine(type: String, name: String, items: [RoutineDraftItem]) async throws {
        let rows = items.map { ["exerciseId": $0.exerciseId, "durationSec": $0.durationSec] as [String: Any] }
        let body = try JSONSerialization.data(withJSONObject: ["type": type.lowercased(), "name": name, "items": rows] as [String: Any])
        _ = try await send("POST", "v1/routines", body: body)
    }
    func deleteRoutine(id: String) async throws { _ = try await send("DELETE", "v1/routines/\(id)", body: nil) }
}

struct RoutineBuilderView: View {
    let type: String   // WARMUP | COOLDOWN
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var items: [RoutineDraftItem] = []
    @State private var picking = false
    @State private var busy = false
    @State private var error = ""
    @State private var askCancel = false
    private var changed: Bool { !name.isEmpty || !items.isEmpty }

    private var total: Int { items.reduce(0) { $0 + $1.durationSec } }
    private var canSave: Bool { !busy && !name.trimmingCharacters(in: .whitespaces).isEmpty && items.count >= 2 }

    var body: some View {
        NavigationStack {
            Form {
                if !error.isEmpty { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("rb-error") } }
                Section(tr("Название")) {
                    TextField(tr("Например, «Разминка перед турником»"), text: $name).accessibilityIdentifier("rb-name")
                }
                Section {
                    ForEach($items) { $it in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(it.name).font(.system(size: 15, weight: .semibold))
                            if let reps = it.reps { Text("× \(reps)").font(.subheadline) }
                            else { Stepper(tf("Время: %@ с", it.durationSec), value: $it.durationSec, in: 5...180, step: 5).font(.subheadline) }
                        }.padding(.vertical, 2).accessibilityIdentifier("rb-item-\(it.name)")
                    }
                    .onDelete { items.remove(atOffsets: $0) }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                    Button { picking = true } label: { Label(tr("Добавить упражнение"), systemImage: "plus.circle.fill") }
                        .accessibilityIdentifier("rb-add")
                } header: {
                    Text(tf("Всего: %@ · %@ упр.", "\(total / 60):" + String(format: "%02d", total % 60), items.count)).accessibilityIdentifier("rb-total")
                } footer: {
                    if items.count < 2 { Text(tr("Добавьте минимум 2 упражнения")) }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(type == "COOLDOWN" ? tr("Новая заминка") : tr("Новая разминка")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { if changed { askCancel = true } else { dismiss() } }.accessibilityIdentifier("rb-cancel") }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "…" : tr("Сохранить")) { Task { await save() } }.disabled(!canSave).accessibilityIdentifier("rb-save")
                }
                ToolbarItem(placement: .bottomBar) { EditButton() }
            }
            .unsavedGuard(changed, ask: $askCancel) { dismiss() }
            .sheet(isPresented: $picking) {
                ExercisePicker { e in
                    items.append(RoutineDraftItem(exerciseId: e.id, name: e.nameRu, durationSec: min(180, max(5, e.defaultDurationSec ?? 30)),
                                                  reps: e.repsOnly == true ? e.defaultReps ?? 10 : nil))
                    error = ""
                }
            }
        }
    }

    private func save() async {
        busy = true; error = ""
        defer { busy = false }
        do {
            try await API.shared.createRoutine(type: type, name: name.trimmingCharacters(in: .whitespaces), items: items)
            onSaved(); dismiss()
        } catch { self.error = errorText(error) }
    }
}
