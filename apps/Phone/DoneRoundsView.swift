import SwiftUI
import TurnikEngine

// Сделанная тренировка по кругам (владелец 28.12.2026): в круге — упражнения и сколько сделано.
// Нажатие на строку: количество, вес, замена (в этом круге или во всех), порядок, «убрать из круга». Сохраняется сразу.

struct DoneRoundsView: View {
    let row: HistoryRow
    var onChanged: () -> Void
    @State private var rounds = DoneRounds([])
    @State private var round = 0
    @State private var bySets = false
    @State private var pool: [ExerciseItem] = []
    @State private var open: Picked?
    @State private var adding = false
    @State private var busy = false
    @State private var error = ""

    /// Строка по месту в списке: после сохранения сервер даёт строкам новые номера.
    private struct Picked: Identifiable { let id: Int }

    private var unit: String { bySets ? tr("Подход") : tr("Круг") }
    private var shown: Int { min(round, rounds.count - 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if rounds.count > 1 {
                HStack {
                    arrow("chevron.left", "done-prev", shown > 0) { round = shown - 1 }
                    Spacer()
                    Text(tf("%@ %@ из %@", unit, shown + 1, rounds.count)).font(.system(size: 17, weight: .heavy)).monospacedDigit().accessibilityIdentifier("done-round")
                    Spacer()
                    arrow("chevron.right", "done-next", shown < rounds.count - 1) { round = shown + 1 }
                }.padding(.bottom, 8)
            }
            ForEach(Array(rounds.lines(in: shown).enumerated()), id: \.element.id) { n, l in
                Button { open = rounds.all.firstIndex { $0.id == l.id }.map { Picked(id: $0) } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(l.name).foregroundStyle(l.skipped ? T.textSecondary : T.text).strikethrough(l.skipped).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Text(l.skipped ? tr("пропущено") : amountText(l)).font(.system(size: 17, weight: .bold)).monospacedDigit().foregroundStyle(l.skipped ? T.textSecondary : T.text)
                        if l.weight(shown) > 0 { Text("+" + kilos(l.weight(shown)) + tr(" кг")).monospacedDigit().foregroundStyle(T.textSecondary) }
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(T.textSecondary)
                    }.font(.system(size: 15)).frame(minHeight: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(busy).accessibilityIdentifier("done-row-\(n)")
                Divider().overlay(T.border)
            }
            Button { adding = true } label: { Label(tr("Добавить упражнение"), systemImage: "plus").frame(minHeight: 44) }
                .disabled(busy || pool.isEmpty).accessibilityIdentifier("done-add")
            if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("done-error") }
        }
        .onAppear { rounds = Self.build(row) }
        .onChange(of: row.exercises) { _, _ in rounds = Self.build(row) }
        .task { await load() }
        .sheet(item: $open) { p in
            if rounds.all.indices.contains(p.id) {
                DoneLineSheet(line: rounds.all[p.id], round: shown, rounds: rounds, unit: unit, pool: pool) { new in open = nil; Task { await save(new) } }
            }
        }
        .sheet(isPresented: $adding) {
            ExercisePickSheet(pool: pool) { e in
                adding = false
                var new = rounds
                let timed = e.exerciseType == "TIME", id = "new-\(UUID().uuidString)"
                new.add(id: id, exerciseId: e.id, name: e.nameRu, amount: timed ? 30 : 10, in: shown, timed: timed)
                Task { if await save(new) { open = Picked(id: rounds.all.count - 1) } }
            }
        }
    }

    private func arrow(_ icon: String, _ id: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { Image(systemName: icon).font(.system(size: 17, weight: .bold)).frame(width: 56, height: 44).background(T.surface, in: RoundedRectangle(cornerRadius: 12)) }
            .buttonStyle(.plain).disabled(!on).opacity(on ? 1 : 0.35)
            .accessibilityIdentifier(id).accessibilityLabel(icon == "chevron.left" ? tr("Назад") : tr("Дальше"))
    }

    private func amountText(_ l: DoneLine) -> String { l.isTimed(shown) ? tf("%@ с", l.amount(shown)) : "\(l.amount(shown))" }
    private func kilos(_ w: Double) -> String { w.rounded() == w ? "\(Int(w))" : String(format: "%.1f", w) }

    private static func build(_ row: HistoryRow) -> DoneRounds {
        DoneRounds(row.exercises.map { x in
            DoneLine(id: x.id ?? UUID().uuidString, exerciseId: x.exerciseId, name: x.name, reps: x.reps,
                     seconds: (x.seconds?.count ?? 0) == x.reps.count ? x.seconds ?? [] : [],
                     weights: x.weights.count == x.reps.count ? x.weights : [], skipped: x.skipped ?? false)
        })
    }

    private func load() async {
        if pool.isEmpty { pool = await API.shared.exerciseCatalogCached().filter { !["BREATHING", "VOCAL", "EYES"].contains($0.category) }.sorted { $0.nameRu < $1.nameRu } }
        if let id = row.workoutId, let w = try? await API.shared.workout(id: id) { bySets = ["SETS_REPS", "LADDER"].contains(w.format) }
    }

    private func energy(_ r: DoneRounds) -> [DoneExercise] {
        r.all.filter { !$0.skipped }.map { l in
            let e = pool.first { $0.id == l.exerciseId }
            let done = l.reps.indices.filter { l.amount($0) > 0 }
            return DoneExercise(name: l.name, muscle: e?.muscleGroupPrimary, isTime: e?.exerciseType == "TIME",
                                amounts: done.map { l.amount($0) }, weights: done.map { l.weight($0) })
        }
    }

    /// Вся запись уходит одним запросом. Не вышло — на экране остаётся то, что на сервере, и причина.
    @discardableResult
    private func save(_ new: DoneRounds) async -> Bool {
        guard new != rounds else { return true }
        busy = true; error = ""; defer { busy = false }
        let list: [[String: Any]] = new.all.map { l in
            var d: [String: Any] = ["name": l.name, "reps": l.reps, "skipped": l.skipped, "weights": l.weights.contains { $0 > 0 } ? l.weights : []]
            if let e = l.exerciseId { d["exerciseId"] = e }
            if !l.seconds.isEmpty, l.seconds.count == l.reps.count { d["seconds"] = l.seconds }
            return d
        }
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var b: [String: Any] = ["finishedAt": iso.string(from: row.startedAt.addingTimeInterval(Double(row.durationSec))), "durationSec": row.durationSec, "exercises": list]
        let kcal = pool.isEmpty ? row.kcal : Model.bodyProfile.kcalAfterEdit(recorded: row.kcal, before: energy(rounds), after: energy(new), secondsBefore: row.durationSec, secondsAfter: row.durationSec)
        if let kcal { b["kcal"] = kcal }
        do {
            _ = try await API.shared.send("PUT", "v1/sessions/\(row.id)", body: try JSONSerialization.data(withJSONObject: b))
        } catch { self.error = tr("Не получилось сохранить") + ": " + errorText(error); return false }
        rounds = new
        NotificationCenter.default.post(name: .turnikHistoryChanged, object: nil)
        onChanged()
        return true
    }
}

/// Одно упражнение в одном круге.
private struct DoneLineSheet: View {
    let line: DoneLine
    let round: Int
    let rounds: DoneRounds
    let unit: String
    let pool: [ExerciseItem]
    var done: (DoneRounds) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var kg = ""
    @State private var askWhere = false
    @State private var askRemove = false
    @State private var everywhere = false
    @State private var picking = false

    private var timed: Bool { line.reps.indices.contains { line.isTimed($0) } }
    private var several: Bool { line.reps.indices.filter { line.amount($0) > 0 }.count > 1 }

    /// Набранные число и вес — в копию записи.
    private var edited: DoneRounds {
        var r = rounds
        if let v = Int(amount), v > 0, v != line.amount(round) { r.setAmount(v, of: line.id, in: round) }
        let w = Double(kg.replacingOccurrences(of: ",", with: ".")) ?? 0
        if w != line.weight(round) { r.setWeight(max(0, w), of: line.id, in: round) }
        return r
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(timed ? tr("Секунды") : tr("Повторы")) {
                    HStack(spacing: 16) {
                        step("minus", "done-minus") { amount = String(max(1, (Int(amount) ?? 0) - 1)) }
                        TextField("", text: $amount).keyboardType(.numberPad).multilineTextAlignment(.center).font(.system(size: 34, weight: .black)).monospacedDigit().accessibilityIdentifier("done-amount")
                        step("plus", "done-plus") { amount = String((Int(amount) ?? 0) + 1) }
                    }
                }
                Section(tr("Дополнительный вес, кг")) {
                    TextField("0", text: $kg).keyboardType(.decimalPad).accessibilityIdentifier("done-kg")
                }
                Section {
                    Button(tr("Заменить упражнение")) { if several { askWhere = true } else { everywhere = true; picking = true } }.accessibilityIdentifier("done-replace")
                    if rounds.all.count > 1 {
                        HStack {
                            Button { var r = edited; r.move(line.id, by: -1); done(r) } label: { Label(tr("Выше"), systemImage: "arrow.up") }.disabled(rounds.all.first?.id == line.id).accessibilityIdentifier("done-up")
                            Spacer()
                            Button { var r = edited; r.move(line.id, by: 1); done(r) } label: { Label(tr("Ниже"), systemImage: "arrow.down") }.disabled(rounds.all.last?.id == line.id).accessibilityIdentifier("done-down")
                        }.buttonStyle(.borderless)
                    }
                    Button(tf("Убрать: %@ %@", unit.lowercased(), round + 1), role: .destructive) { askRemove = true }.accessibilityIdentifier("done-remove")
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(line.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { dismiss() }.accessibilityIdentifier("done-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { done(edited) }.accessibilityIdentifier("done-ok") }
            }
            .confirmationDialog(tr("Где заменить?"), isPresented: $askWhere, titleVisibility: .visible) {
                Button(tf("Только здесь: %@ %@", unit.lowercased(), round + 1)) { everywhere = false; picking = true }.accessibilityIdentifier("done-replace-one")
                Button(tr("Везде")) { everywhere = true; picking = true }.accessibilityIdentifier("done-replace-all")
            }
            .confirmationDialog(tr("Убрать упражнение из записи?"), isPresented: $askRemove, titleVisibility: .visible) {
                Button(tr("Убрать"), role: .destructive) { var r = rounds; r.remove(line.id, from: round); done(r) }.accessibilityIdentifier("done-remove-ok")
            }
            .sheet(isPresented: $picking) {
                ExercisePickSheet(pool: pool, similarTo: line.id) { e in
                    picking = false
                    var r = edited; r.replace(line.id, with: e.id, name: e.nameRu, in: everywhere ? nil : round); done(r)
                }
            }
            .onAppear { if amount.isEmpty { amount = line.skipped ? "" : String(line.amount(round)); kg = line.weight(round) > 0 ? String(format: "%g", line.weight(round)) : "" } }
        }
    }

    private func step(_ icon: String, _ id: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { Image(systemName: icon).font(.system(size: 20, weight: .bold)).frame(width: 52, height: 52).background(T.surface, in: Circle()) }
            .buttonStyle(.plain).accessibilityIdentifier(id)
    }
}

/// Выбор упражнения из каталога.
struct ExercisePickSheet: View {
    let pool: [ExerciseItem]
    var similarTo: String? = nil
    var choose: (ExerciseItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var filtered: [ExerciseItem] { Array(pool.matching(query).prefix(query.isEmpty ? pool.count : 120)) }

    /// Похожие на заменяемое, пока ничего не искали — как в выборе при замене в плане.
    private var similar: [ExerciseItem] {
        guard query.isEmpty, let ref = pool.first(where: { $0.id == similarTo }) else { return [] }
        return SimilarExercise.rank(pool.map(\.similar), like: ref.similar).prefix(8).compactMap { s in pool.first { $0.id == s.id } }
    }

    private func row(_ e: ExerciseItem) -> some View {
        Button { choose(e) } label: { ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: query) }
            .listRowBackground(T.surface).accessibilityIdentifier("se-ex-\(e.id)")
    }

    var body: some View {
        NavigationStack {
            List {
                if !similar.isEmpty {
                    let ids = Set(similar.map(\.id))
                    Section(tr("Похожие")) { ForEach(similar) { row($0) } }
                    Section(tr("Все упражнения")) { ForEach(filtered.filter { !ids.contains($0.id) }) { row($0) } }
                } else {
                    ForEach(filtered) { row($0) }
                }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: tr("Найти упражнение…"))
            .navigationTitle(tr("Выбрать упражнение")).navigationBarTitleDisplayMode(.inline)
            .overlay { if filtered.isEmpty { Text(tr("Ничего не найдено")).foregroundStyle(T.textSecondary) } }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { dismiss() } } }
        }
    }
}
