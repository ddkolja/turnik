import SwiftUI

/// Тренировки, которые ещё не на сервере: что это было, отправить сейчас или удалить.
struct UnsentView: View {
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Item] = []
    @State private var names: [String: String] = [:]
    @State private var busy: UUID?
    @State private var notes: [UUID: String] = [:]
    @State private var removing: Item?

    struct Item: Identifiable {
        let id: UUID
        let workoutId: String?, title: String, at: Date?, seconds: Int, kcal: Int?
        let lines: [(name: String, value: String)]
        let rejected: Bool

        init(_ id: UUID) {
            let b = Outbox.body(id).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            self.id = id
            workoutId = b["workoutId"] as? String
            title = b["title"] as? String ?? ""
            at = (b["startedAt"] as? String).flatMap { iso.date(from: $0) }
            seconds = b["durationSec"] as? Int ?? 0
            kcal = b["kcal"] as? Int
            lines = (b["exercises"] as? [[String: Any]] ?? []).map { x in
                let reps = (x["reps"] as? [Int] ?? []).map(String.init).joined(separator: " · ")
                return (x["name"] as? String ?? "", x["skipped"] as? Bool == true ? tr("пропущено") : reps)
            }
            rejected = Outbox.isRejected(id) && !Outbox.isPending(id)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty { Text(tr("Всё отправлено")).foregroundStyle(T.textSecondary).accessibilityIdentifier("unsent-empty") }
                ForEach(items) { it in
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name(it)).font(.headline).accessibilityIdentifier("unsent-name")
                            Text([it.at.map { $0.formatted(.dateTime.day().month().hour().minute().locale(AppLang.locale)) }, durationText(it.seconds), it.kcal.map { tf("%@ ккал", $0) }].compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(T.textSecondary)
                        }
                        ForEach(Array(it.lines.enumerated()), id: \.offset) { _, l in
                            HStack(alignment: .firstTextBaseline) { Text(l.name); Spacer(); Text(l.value).foregroundStyle(T.textSecondary).monospacedDigit() }.font(.subheadline)
                        }
                        Button { Task { await send(it) } } label: { Label(busy == it.id ? tr("Отправляю…") : tr("Отправить сейчас"), systemImage: "arrow.up.circle") }
                            .disabled(busy != nil).accessibilityIdentifier("unsent-send")
                        Button(role: .destructive) { removing = it } label: { Label(tr("Удалить"), systemImage: "trash") }
                            .disabled(busy != nil).accessibilityIdentifier("unsent-delete")
                    } footer: {
                        Text(notes[it.id] ?? (it.rejected ? tr("Сервер её не принял. Можно отправить ещё раз.") : tr("Лежит на телефоне. Отправится сама, когда появится связь.")))
                            .accessibilityIdentifier("unsent-note")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Не отправлено")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Закрыть")) { dismiss() }.accessibilityIdentifier("unsent-close") } }
            .confirmationDialog(tr("Удалить эту тренировку?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { it in
                Button(tr("Удалить"), role: .destructive) { m.dropUnsent(it.id); reload() }.accessibilityIdentifier("unsent-delete-ok")
                Button(tr("Отмена"), role: .cancel) {}
            } message: { _ in Text(tr("В дневник она не попадёт, вернуть её будет нельзя.")) }
            .onAppear { reload() }
            .onChange(of: m.unsent) { _, _ in reload() }
            .task { names = Dictionary(((try? await API.shared.workouts()) ?? []).map { ($0.id, $0.nameRu) }, uniquingKeysWith: { a, _ in a }) }
        }
    }

    private func name(_ it: Item) -> String { !it.title.isEmpty ? it.title : it.workoutId.flatMap { names[$0] } ?? tr("Тренировка") }
    private func reload() { items = Array(Set(Outbox.pending + Outbox.rejected)).map(Item.init).sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) } }
    private func send(_ it: Item) async {
        busy = it.id; defer { busy = nil }
        notes[it.id] = await m.sendUnsent(it.id)
        if notes[it.id] == nil { NotificationCenter.default.post(name: .turnikHistoryChanged, object: nil) }
        reload()
    }
}
