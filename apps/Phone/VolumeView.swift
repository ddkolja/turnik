import SwiftUI

// «Сумма»: цель на всю тренировку («1000 отжиманий»). Ни кругов, ни заданного отдыха: вбиваешь подходы, остаток уменьшается,
// число подходов и отдых между ними считаются сами. Набранное хранится на телефоне и переживает перезапуск.

private struct VolumeSet: Codable, Equatable { var reps: Int; var at: Double; var restSec: Int }
private struct VolumeDraft: Codable {
    var exerciseId: String; var name: String; var goal: Int; var sets: [VolumeSet]; var startedAt: Double; var clientKey: String
    var owner: String?          // чья «Сумма»: после выхода её не должна увидеть другая учётка
}

struct VolumeView: View {
    var onClose: () -> Void
    private static let draftKey = "turnik.volume.draft"

    @State private var pool: [ExerciseItem] = []
    @State private var pickedId = ""
    @State private var pickedName = ""
    @State private var goal = 1000
    @State private var started = false
    @State private var startedAt = Date()
    @State private var clientKey = UUID().uuidString
    @State private var sets: [VolumeSet] = []
    @State private var draft = ""
    @State private var picking = false
    @State private var query = ""
    @State private var saving = false
    @State private var saved = false
    @State private var error = ""
    @State private var askDrop = false

    private var done: Int { sets.reduce(0) { $0 + $1.reps } }
    private var left: Int { max(0, goal - done) }
    private var lastAt: Date { sets.last.map { Date(timeIntervalSince1970: $0.at) } ?? startedAt }
    /// До минуты — секунды, дальше «12:05» и «33:21:01».
    private func rest(_ s: Int) -> String { s < 60 ? tf("отдых %@ с", max(0, s)) : tf("отдых %@", mmss(s)) }

    var body: some View {
        NavigationStack {
            Group { if started { running } else { setup } }
                .background(T.bg)
                .navigationTitle(tr("Сумма")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button(tr("Закрыть"), action: onClose).accessibilityIdentifier("vol-close") }
                    if started, !sets.isEmpty, !saved { ToolbarItem(placement: .topBarTrailing) { Button(tr("Удалить"), role: .destructive) { askDrop = true }.accessibilityIdentifier("vol-drop") } }
                }
                .confirmationDialog(tr("Удалить начатую «Сумму»?"), isPresented: $askDrop, titleVisibility: .visible) {
                    Button(tr("Удалить"), role: .destructive) { sets = []; persist(); started = false }.accessibilityIdentifier("vol-drop-ok")
                    Button(tr("Отмена"), role: .cancel) {}
                } message: { Text(tr("Набранные подходы пропадут и в историю не попадут.")) }
                .sheet(isPresented: $picking) { picker }
        }
        .task { await load() }
    }

    // MARK: выбор упражнения и цели
    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(tr("Цель на всю тренировку: например тысяча отжиманий. Вбиваешь каждый подход — остаток уменьшается. Сколько вышло подходов, посчитается само, отдых никто не задаёт: он идёт сам собой от подхода до подхода."))
                    .font(.subheadline).foregroundStyle(T.textSecondary)
                Button { picking = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pickedId.isEmpty ? tr("Выбрать упражнение") : pickedName).font(.headline).foregroundStyle(T.text)
                        Text(pickedId.isEmpty ? tr("отжимания, подтягивания, приседания…") : tr("нажми, чтобы поменять")).font(.caption).foregroundStyle(T.textSecondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        .background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border))
                }.buttonStyle(.plain).accessibilityIdentifier("vol-pick")
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr("Цель")).font(.system(size: 12, weight: .heavy)).foregroundStyle(T.textSecondary)
                    HStack(spacing: 10) {
                        Button { goal = max(10, goal - 100) } label: { Text("−").font(.title2.bold()).frame(width: 46, height: 46).background(T.bg, in: RoundedRectangle(cornerRadius: 12)) }.accessibilityIdentifier("vol-minus")
                        TextField("", text: Binding(get: { String(goal) }, set: { goal = max(1, min(100000, Int($0.filter(\.isNumber)) ?? 0)) }))
                            .keyboardType(.numberPad).multilineTextAlignment(.center).font(.system(size: 30, weight: .heavy))
                            .accessibilityIdentifier("vol-goal")
                        Button { goal = min(100000, goal + 100) } label: { Text("+").font(.title2.bold()).frame(width: 46, height: 46).background(T.bg, in: RoundedRectangle(cornerRadius: 12)) }.accessibilityIdentifier("vol-plus")
                    }
                    Chips(options: [100, 200, 300, 500, 1000].map { (String($0), String($0)) }, isOn: { goal == Int($0) }, tap: { goal = Int($0) ?? goal }, idPrefix: "vol-goal-")
                }.padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border))
                Button { start() } label: {
                    Text(tr("Начать")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(pickedId.isEmpty ? T.surface : T.accent, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(pickedId.isEmpty ? T.textSecondary : T.onAccent)
                }.disabled(pickedId.isEmpty).accessibilityIdentifier("vol-start")
            }.padding(16)
        }
    }

    private var picker: some View {
        NavigationStack {
            List(filtered) { e in
                Button { pickedId = e.id; pickedName = e.nameRu; picking = false } label: { ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: query) }
                    .listRowBackground(T.surface).accessibilityIdentifier("vol-ex-\(e.id)")
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .searchable(text: $query, prompt: tr("Найти упражнение…"))
            .navigationTitle(tr("Выбрать упражнение")).navigationBarTitleDisplayMode(.inline)
            .overlay { if filtered.isEmpty { Text(tr("Ничего не найдено")).foregroundStyle(T.textSecondary) } }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { picking = false } } }
        }
    }
    private var filtered: [ExerciseItem] {
        Array(pool.matching(query).prefix(query.isEmpty ? pool.count : 120))
    }

    // MARK: набор подходов
    private var running: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let now = ctx.date
            VStack(spacing: 0) {
                HStack {
                    Text(pickedName).font(.subheadline.weight(.heavy)).foregroundStyle(T.textSecondary)
                    Spacer()
                    Text(mmss(Int(now.timeIntervalSince(startedAt)))).font(.subheadline.weight(.heavy).monospacedDigit()).foregroundStyle(T.textSecondary)
                }.padding(.horizontal, 16).padding(.top, 8)
                VStack(spacing: 4) {
                    Text("\(left)").font(.system(size: 84, weight: .heavy)).foregroundStyle(left > 0 ? T.text : T.good)
                        .minimumScaleFactor(0.5).accessibilityIdentifier("vol-left")
                    Text(left > 0 ? tf("осталось из %@", goal) : tf("цель взята: %@", goal)).font(.system(size: 12, weight: .heavy)).foregroundStyle(T.textSecondary)
                    ProgressView(value: Double(min(done, goal)), total: Double(max(1, goal))).tint(T.accent).padding(.vertical, 8)
                    Text("\(tr("сделано")) \(done) · \(tr("подходов")) \(sets.count) · \(rest(Int(now.timeIntervalSince(lastAt))))")
                        .font(.footnote.weight(.semibold)).foregroundStyle(T.textSecondary).accessibilityIdentifier("vol-stat")
                }.padding(.horizontal, 16).padding(.top, 8)
                HStack(spacing: 8) {
                    TextField(tr("сколько"), text: $draft).keyboardType(.numberPad).multilineTextAlignment(.center)
                        .font(.system(size: 26, weight: .heavy)).padding(10).background(T.surface, in: RoundedRectangle(cornerRadius: 14))
                        .onChange(of: draft) { _, v in draft = String(v.filter(\.isNumber).prefix(4)) }.accessibilityIdentifier("vol-draft")
                    Button { add() } label: {
                        Text(tr("Засчитать")).font(.headline).padding(.horizontal, 18).frame(maxHeight: .infinity)
                            .background(draft.isEmpty ? T.surface : T.accent, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(draft.isEmpty ? T.textSecondary : T.onAccent)
                    }.disabled(draft.isEmpty || saved).accessibilityIdentifier("vol-add")
                }.frame(height: 56).padding(.horizontal, 16).padding(.top, 14)
                Chips(options: quick.map { (String($0), String($0)) }, isOn: { _ in false }, tap: { draft = $0 }, idPrefix: "vol-quick-").padding(.horizontal, 16).padding(.top, 10)
                List {
                    ForEach(Array(sets.enumerated()), id: \.offset) { i, s in
                        HStack {
                            Text("\(tr("Подход")) \(i + 1) — \(s.reps)").font(.subheadline.weight(.bold))
                            Spacer()
                            Text(rest(s.restSec)).font(.caption).foregroundStyle(T.textSecondary)
                        }.listRowBackground(T.surface)
                            .swipeActions { Button(role: .destructive) { remove(i) } label: { Label(tr("Удалить подход"), systemImage: "trash") } }
                    }
                }.scrollContentBackground(.hidden).accessibilityIdentifier("vol-sets")
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red).padding(.horizontal, 16) }
                Button { Task { await save() } } label: {
                    Text(saved ? tr("Записано в историю") : saving ? tr("Сохраняю…") : tr("Закончить и записать")).font(.headline)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(saved ? T.good : T.text, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(saved ? T.onAccent : T.bg)
                }.disabled(sets.isEmpty || saving || saved).padding(16).accessibilityIdentifier(saved ? "vol-saved" : "vol-save")
            }
        }
    }
    private var quick: [Int] {
        var v: [Int] = []
        for n in [10, 15, 20, 25, 30] + (sets.last.map { [$0.reps] } ?? []) where !v.contains(n) { v.append(n) }
        return Array(v.prefix(6))
    }

    // MARK: действия
    private func load() async {
        if let d = UserDefaults.standard.data(forKey: Self.draftKey), let v = try? JSONDecoder().decode(VolumeDraft.self, from: d), !v.sets.isEmpty, v.owner == nil || v.owner == TokenStore.account {
            pickedId = v.exerciseId; pickedName = v.name; goal = v.goal; sets = v.sets
            startedAt = Date(timeIntervalSince1970: v.startedAt); clientKey = v.clientKey; started = true
        }
        guard pool.isEmpty else { return }
        pool = ((try? await API.shared.exerciseCatalog()) ?? []).filter {
            $0.exerciseType == "REPS" && !["BREATHING", "VOCAL", "EYES"].contains($0.category)
        }.sorted { $0.nameRu < $1.nameRu }
    }
    private func start() { startedAt = Date(); clientKey = UUID().uuidString; started = true }
    private func add() {
        guard let n = Int(draft), n > 0, !saved else { return }
        sets.append(VolumeSet(reps: n, at: Date().timeIntervalSince1970, restSec: max(0, Int(Date().timeIntervalSince(lastAt)))))
        draft = ""; persist()
    }
    private func remove(_ i: Int) { guard !saved, sets.indices.contains(i) else { return }; sets.remove(at: i); persist() }
    private func persist() {
        if sets.isEmpty { UserDefaults.standard.removeObject(forKey: Self.draftKey); return }
        let d = VolumeDraft(exerciseId: pickedId, name: pickedName, goal: goal, sets: sets, startedAt: startedAt.timeIntervalSince1970, clientKey: clientKey, owner: TokenStore.account)
        if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: Self.draftKey) }
    }
    private func save() async {
        guard !sets.isEmpty, !saving, !saved else { return }
        saving = true; error = ""
        // Конец — последний подход: забытая и записанная назавтра «Сумма» не должна длиться сутки.
        let end = max(lastAt, startedAt), iso = ISO8601DateFormatter()
        let body: [String: Any] = [
            "clientKey": clientKey, "status": "finished", "startedAt": iso.string(from: startedAt), "finishedAt": iso.string(from: end),
            "durationSec": max(0, Int(end.timeIntervalSince(startedAt))), "planVersion": 1, "deviceOrigin": "phone",
            "title": "\(goal) \(pickedName.lowercased())", "kind": "volume",
            "exercises": [["exerciseId": pickedId, "name": pickedName, "sets": sets.count, "reps": sets.map(\.reps), "skipped": false]],
            "events": [Any](),
        ]
        do {
            let data = try JSONSerialization.data(withJSONObject: body)
            try await API.shared.submit(data)
            saved = true; UserDefaults.standard.removeObject(forKey: Self.draftKey)
        } catch { self.error = tr("Не удалось записать. Подходы сохранены в телефоне — попробуй ещё раз.") }
        saving = false
    }
}
