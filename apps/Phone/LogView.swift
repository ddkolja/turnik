import SwiftUI

// «Внести тренировку»: вписать уже сделанное без таймера и кругов. Выбрал упражнение, вписал подходы (повторы или секунды,
// для упражнений с отягощением — вес), указал минуты. Запись идёт обычным приёмом результата и попадает в историю и прогресс.

private struct LogRow: Identifiable, Equatable {
    let id = UUID()
    let exerciseId: String; let name: String; let isTime: Bool; let weighted: Bool
    var values: [Int] = []
    var weight: Double = 0
}

struct LogView: View {
    var onClose: () -> Void
    @State private var pool: [ExerciseItem] = []
    @State private var rows: [LogRow] = []
    @State private var drafts: [UUID: String] = [:]
    @State private var name = ""
    @State private var minutes = 45
    @State private var picking = false
    @State private var query = ""
    @State private var saving = false
    @State private var saved = false
    @State private var error = ""
    @State private var clientKey = UUID().uuidString

    @State private var askCancel = false
    private var changed: Bool { !saved && (!rows.isEmpty || !name.isEmpty) }
    private var hasSets: Bool { rows.contains { !$0.values.isEmpty } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Уже потренировался — просто впиши, что сделал. Ни таймера, ни кругов: выбираешь упражнение и записываешь подходы. Попадёт в историю и в прогресс."))
                        .font(.subheadline).foregroundStyle(T.textSecondary)
                    TextField(tr("Название (не обязательно)"), text: $name).padding(12)
                        .background(T.surface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(T.border))
                        .accessibilityIdentifier("log-name")
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in rowCard(i, r) }
                    Button { picking = true } label: {
                        Text(tr("+ Добавить упражнение")).font(.system(size: 15, weight: .heavy)).foregroundStyle(T.accentText)
                            .frame(maxWidth: .infinity).padding(13)
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(T.border, style: StrokeStyle(lineWidth: 1, dash: [5])))
                    }.accessibilityIdentifier("log-add-ex")
                    HStack {
                        Text(tr("Сколько минут занял")).font(.system(size: 14, weight: .bold)).foregroundStyle(T.text)
                        Spacer()
                        Button { minutes = max(0, minutes - 5) } label: { Text("−").frame(width: 32, height: 32).overlay(Circle().stroke(T.border)) }.accessibilityIdentifier("log-min-minus")
                        Text("\(minutes)").font(.system(size: 16, weight: .heavy)).frame(minWidth: 40).accessibilityIdentifier("log-min")
                        Button { minutes += 5 } label: { Text("+").frame(width: 32, height: 32).overlay(Circle().stroke(T.border)) }.accessibilityIdentifier("log-min-plus")
                    }.padding(.horizontal, 14).padding(.vertical, 11).background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border))
                    if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red) }
                    Button { Task { await save() } } label: {
                        Text(saved ? tr("Записано в историю") : saving ? tr("Сохраняю…") : tr("Записать тренировку")).font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(saved ? T.good : T.accent, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(T.onAccent)
                            .opacity(hasSets || saved ? 1 : 0.5)
                    }.disabled(!hasSets || saving || saved).accessibilityIdentifier(saved ? "log-saved" : "log-save")
                }.padding(16)
            }
            .background(T.bg)
            .navigationTitle(tr("Внести тренировку")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(tr("Закрыть")) { if changed { askCancel = true } else { onClose() } }.accessibilityIdentifier("log-close") } }
            .unsavedGuard(changed, ask: $askCancel, close: onClose)
            .sheet(isPresented: $picking) { picker }
        }
        .task { await loadPool() }
    }

    private func rowCard(_ i: Int, _ r: LogRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(r.name).font(.system(size: 15, weight: .heavy)).foregroundStyle(T.text).lineLimit(1)
                Spacer()
                Button { rows.remove(at: i) } label: { Image(systemName: "xmark").foregroundStyle(.red) }.accessibilityIdentifier("log-remove-\(i)")
            }
            if r.values.isEmpty {
                Text(tr("подходов пока нет")).font(.caption).foregroundStyle(T.textSecondary)
            } else {
                LogSetChips(items: r.values.enumerated().map { ($0.offset, "\($0.element)" + (r.isTime ? tr("с") : "")) }) { n in
                    if !saved { rows[i].values.remove(at: n) }
                }
            }
            HStack(spacing: 8) {
                TextField(r.isTime ? tr("секунд") : tr("повторов"), text: Binding(get: { drafts[r.id] ?? "" }, set: { drafts[r.id] = String($0.filter(\.isNumber).prefix(4)) }))
                    .keyboardType(.numberPad).padding(10).background(T.bg, in: RoundedRectangle(cornerRadius: 10)).accessibilityIdentifier("log-input-\(i)")
                Button {
                    guard let n = Int(drafts[r.id] ?? ""), n > 0, !saved else { return }
                    rows[i].values.append(n); drafts[r.id] = ""
                } label: { Text(tr("Добавить")).font(.system(size: 14, weight: .heavy)).padding(.horizontal, 14).frame(maxHeight: .infinity)
                    .background((drafts[r.id] ?? "").isEmpty ? T.surface : T.text, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle((drafts[r.id] ?? "").isEmpty ? T.textSecondary : T.bg) }
                    .accessibilityIdentifier("log-add-\(i)")
            }.frame(height: 44)
            if r.weighted {
                HStack(spacing: 8) {
                    Text(tr("Вес")).font(.system(size: 12, weight: .bold)).foregroundStyle(T.textSecondary)
                    Button { rows[i].weight = max(0, r.weight - 2.5) } label: { Text("−").frame(width: 32, height: 32).overlay(Circle().stroke(T.border)) }
                    Text(r.weight > 0 ? "\(r.weight.formatted()) \(tr("кг"))" : tr("без веса")).font(.system(size: 14, weight: .heavy)).frame(minWidth: 70)
                        .foregroundStyle(r.weight > 0 ? T.accentText : T.textSecondary)
                    Button { rows[i].weight = min(500, r.weight + 2.5) } label: { Text("+").frame(width: 32, height: 32).overlay(Circle().stroke(T.border)) }
                }
            }
        }.padding(12).background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border))
    }

    private var picker: some View {
        NavigationStack {
            List(filtered) { e in
                Button {
                    rows.append(LogRow(exerciseId: e.id, name: e.nameRu, isTime: e.exerciseType == "TIME", weighted: e.isWeighted ?? false))
                    picking = false
                } label: { ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: query) }.listRowBackground(T.surface).accessibilityIdentifier("log-ex-\(e.id)")
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: tr("Найти упражнение…"))
            .navigationTitle(tr("Что делал")).navigationBarTitleDisplayMode(.inline)
            .overlay { if filtered.isEmpty { Text(tr("Ничего не найдено")).foregroundStyle(T.textSecondary) } }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { picking = false } } }
        }
    }
    private var filtered: [ExerciseItem] {
        Array(pool.matching(query).prefix(query.isEmpty ? pool.count : 120))
    }

    private func loadPool() async {
        guard pool.isEmpty else { return }
        pool = ((try? await API.shared.exerciseCatalog()) ?? []).filter { !["BREATHING", "VOCAL", "EYES"].contains($0.category) }.sorted { $0.nameRu < $1.nameRu }
    }

    private func save() async {
        guard hasSets, !saving, !saved else { return }
        saving = true; error = ""
        let done = rows.filter { !$0.values.isEmpty }
        let end = Date(), dur = max(0, minutes) * 60, start = end.addingTimeInterval(-Double(dur)), iso = ISO8601DateFormatter()
        let exercises: [[String: Any]] = done.map { r in
            var x: [String: Any] = ["exerciseId": r.exerciseId, "name": r.name, "sets": r.values.count, "reps": r.values, "skipped": false]
            if r.weight > 0 { x["weights"] = r.values.map { _ in r.weight } }
            return x
        }
        let body: [String: Any] = [
            "clientKey": clientKey, "status": "finished", "startedAt": iso.string(from: start), "finishedAt": iso.string(from: end),
            "durationSec": dur, "planVersion": 1, "deviceOrigin": "phone",
            "title": name.trimmingCharacters(in: .whitespaces).isEmpty ? tr("Записанная тренировка") : name.trimmingCharacters(in: .whitespaces),
            "exercises": exercises, "events": [Any](),
        ]
        do {
            try await API.shared.submit(try JSONSerialization.data(withJSONObject: body))
            saved = true
        } catch { self.error = tr("Не удалось записать. Проверь связь и попробуй ещё раз.") }
        saving = false
    }
}

/// Подходы чипами в несколько строк; нажатие убирает подход.
private struct LogSetChips: View {
    let items: [(Int, String)]
    let tap: (Int) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.0) { n, label in
                Button { tap(n) } label: {
                    Text(label).font(.system(size: 13, weight: .heavy)).foregroundStyle(T.onAccent).padding(.horizontal, 11).padding(.vertical, 6)
                        .background(T.accent, in: Capsule())
                }.accessibilityIdentifier("log-set-\(n)")
            }
        }
    }
}
