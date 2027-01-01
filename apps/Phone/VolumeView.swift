import SwiftUI
import TurnikEngine

// «Сумма»: общее число на упражнение («1000 отжиманий», потом «1000 приседаний»). Ни кругов, ни заданного отдыха: вбиваешь подходы,
// остаток уменьшается. Здесь выбирают, что набирать, разминку и заминку; сама тренировка идёт в обычном плеере и на часах.
// `running` — только для набранного в прежних сборках: начатое там можно закончить.

/// Упражнение и сколько его набрать.
private struct SumItem: Codable, Identifiable, Equatable { var id = UUID().uuidString; var spec: ExerciseSpec; var goal: Int }
/// Выбор прошлого раза: в следующий он уже стоит.
private struct SumSetup: Codable { var items: [SumItem] = []; var warm: CardDraft.Phase?; var cool: CardDraft.Phase? }

private struct VolumeSet: Codable, Equatable { var reps: Int; var at: Double; var restSec: Int }
private struct VolumeDraft: Codable {
    var exerciseId: String; var name: String; var goal: Int; var sets: [VolumeSet]; var startedAt: Double; var clientKey: String
    var owner: String?          // чья «Сумма»: после выхода её не должна увидеть другая учётка
}

struct VolumeView: View {
    @ObservedObject var m: Model
    var onClose: () -> Void
    private static var setupKey: String { "turnik.sum.setup.\(TokenStore.account ?? "")" }
    private static let draftKey = "turnik.volume.draft"

    @State private var pool: [ExerciseItem] = []
    @State private var pickedId = ""
    @State private var pickedName = ""
    @State private var goal = 1000
    @State private var started = false
    @State private var startedAt = Date()
    @State private var clientKey = UUID().uuidString
    @State private var sets: [VolumeSet] = []
    @State private var draft = ""   // сначала пусто, дальше предлагается число прошлого подхода
    @FocusState private var typing: Bool
    @State private var picking = false
    @State private var items: [SumItem] = []
    @State private var warm = CardPhase(include: true, selected: nil, options: [])
    @State private var cool = CardPhase(include: true, selected: nil, options: [])
    @State private var starting = false
    @State private var query = ""
    @State private var saving = false
    @State private var saved = false
    @State private var error = ""
    @State private var askDrop = false
    @State private var rest: [SumCarry] = []

    private var done: Int { sets.reduce(0) { $0 + $1.reps } }
    private var left: Int { max(0, goal - done) }
    private var lastAt: Date { sets.last.map { Date(timeIntervalSince1970: $0.at) } ?? startedAt }
    /// До минуты — секунды, дальше «12:05» и «33:21:01».
    private func restText(_ s: Int) -> String { s < 60 ? tf("отдых %@ с", max(0, s)) : tf("отдых %@", mmss(s)) }

    var body: some View {
        NavigationStack {
            Group { if started { running } else { setup } }
                .background(T.bg)
                .navigationTitle(tr("Сумма")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarLeading) { Button(tr("Закрыть"), action: onClose).accessibilityIdentifier("vol-close") }
                    if started, !sets.isEmpty, !saved { ToolbarItem(placement: .topBarTrailing) { Button(tr("Удалить"), role: .destructive) { askDrop = true }.accessibilityIdentifier("vol-drop") } }
                }
                .confirmationDialog(tr("Удалить начатую «Сумму»?"), isPresented: $askDrop, titleVisibility: .visible) {
                    Button(tr("Удалить"), role: .destructive) { sets = []; draft = ""; persist(); started = false }.accessibilityIdentifier("vol-drop-ok")
                    Button(tr("Отмена"), role: .cancel) {}
                } message: { Text(tr("Набранные подходы пропадут и в историю не попадут.")) }
                .sheet(isPresented: $picking) { picker }
        }
        .task { await load() }
    }

    // MARK: что набирать
    private var setup: some View {
        List {
            if !rest.isEmpty {
                Section(tr("Осталось с прошлого раза")) {
                    ForEach(rest) { c in
                        HStack { Text(c.spec.nameRu).foregroundStyle(T.text); Spacer(); Text(tf("%@ из %@", c.left, c.goal)).monospacedDigit().foregroundStyle(T.textSecondary) }
                            .accessibilityIdentifier("vol-rest-\(c.id)")
                    }
                    .onDelete { rest.remove(atOffsets: $0); SumCarry.write(rest) }
                    Button { Task { await start(rest.map { SumItem(spec: $0.spec, goal: $0.left) }, before: Dictionary(rest.map { ($0.id, $0.done) }, uniquingKeysWith: { a, _ in a })) } } label: {
                        Label(tr("Продолжить с остатка"), systemImage: "play.fill")
                    }.disabled(starting).accessibilityIdentifier("vol-continue")
                }.listRowBackground(T.surface)
            }
            Section {
                ForEach($items) { $it in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(it.spec.nameRu).font(.headline).foregroundStyle(T.text)
                        SecondsField(title: tr("Сколько всего"), value: $it.goal, range: 1...10000, step: 50, unit: "", live: true, id: "vol-goal")
                        Chips(options: [100, 200, 300, 500, 1000].map { (String($0), String($0)) }, isOn: { it.goal == Int($0) }, tap: { it.goal = Int($0) ?? it.goal }, idPrefix: "vol-goal-")
                    }.padding(.vertical, 4)
                }
                .onDelete { items.remove(atOffsets: $0) }
                .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                Button { picking = true } label: { Label(tr("Добавить упражнение"), systemImage: "plus") }.accessibilityIdentifier("vol-pick")
            } footer: {
                Text(tr("Вбиваешь каждый подход, остаток уменьшается. Отдыхаешь сколько нужно. Упражнения можно чередовать в любой момент."))
            }.listRowBackground(T.surface)
            phase(tr("Разминка"), id: "warmup", $warm)
            phase(tr("Заминка"), id: "cooldown", $cool)
        }
        .scrollContentBackground(.hidden).scrollDismissesKeyboard(.immediately)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(T.heart).multilineTextAlignment(.center).accessibilityIdentifier("vol-error") }
                Button { Task { await start(items) } } label: {
                    Text(starting ? tr("Загрузка…") : tr("Начать")).font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                }.buttonStyle(.borderedProminent).tint(T.accent).disabled(items.isEmpty || starting).accessibilityIdentifier("vol-start")
            }.padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
        }
    }

    @ViewBuilder private func phase(_ title: String, id: String, _ p: Binding<CardPhase>) -> some View {
        if !p.wrappedValue.options.isEmpty {
            Section(title) {
                Toggle(tr("Включить"), isOn: p.include).tint(T.accent).accessibilityIdentifier("vol-\(id)-toggle")
                if p.wrappedValue.include {
                    Picker(tr("Набор"), selection: p.selected) {
                        ForEach(p.wrappedValue.options) { o in Text("\(o.name) · " + tf("%@ мин", max(1, (o.totalSec + 30) / 60))).tag(Optional(o.id)) }
                    }.pickerStyle(.navigationLink).accessibilityIdentifier("vol-\(id)-picker")
                }
            }.listRowBackground(T.surface)
        }
    }

    private static func routines(_ type: String, _ saved: CardDraft.Phase?) async -> CardPhase {
        async let own = API.shared.ownRoutines(type: type)
        async let common = API.shared.routines(type: type)
        let mine = (try? await own) ?? [], all = mine + ((try? await common) ?? []).filter { r in !mine.contains { $0.id == r.id } }
        let options = all.map { CardOption(id: $0.id, name: $0.name, totalSec: $0.totalSec, items: $0.items, isDefault: $0.isDefault) }
        let picked = options.first { $0.id == saved?.selected } ?? options.first(where: \.isDefault) ?? options.first
        return CardPhase(include: true, selected: picked?.id, options: options)
    }

    /// Набор разминки или заминки; без сети — тренировка начнётся без него только с ведома человека.
    private func routine(_ p: CardPhase) async throws -> (name: String, items: [PlanItem]) {
        guard p.include, let id = p.selected else { return ("", []) }
        let plan = try JSONDecoder().decode(PlanInput.self, from: try await API.shared.routinePlanData(id: id))
        return (p.options.first { $0.id == id }?.name ?? "", plan.main)
    }

    /// `before` — сколько уже сделано в другие дни, по упражнению.
    private func start(_ items: [SumItem], before: [String: Int] = [:]) async {
        starting = true; error = ""; defer { starting = false }
        hideKeyboard()
        UserDefaults.standard.set(try? JSONEncoder().encode(SumSetup(items: self.items, warm: .init(include: warm.include, selected: warm.selected), cool: .init(include: cool.include, selected: cool.selected))), forKey: Self.setupKey)
        do {
            async let w = routine(warm)
            async let c = routine(cool)
            let (warmup, cooldown) = try await (w, c)
            let main = items.map { i -> PlanItem in
                var p = PlanItem(id: i.id, sets: 1, targetReps: i.goal, exercise: i.spec)
                p.doneBefore = before[i.spec.id]
                return p
            }
            let input = PlanInput(main: main, cycles: 1, cycleRestSec: 0, warmupItems: warmup.items, cooldownItems: cooldown.items, format: "VOLUME")
            guard var o = try JSONSerialization.jsonObject(with: JSONEncoder().encode(input)) as? [String: Any] else { return }
            o["warmupName"] = warmup.name; o["cooldownName"] = cooldown.name
            m.wakeWatch()
            onClose()
            try m.launch(JSONSerialization.data(withJSONObject: o), title: items.map { "\($0.goal) \($0.spec.nameRu.lowercased())" }.joined(separator: ", ")) { await start(items, before: before) }
        } catch { self.error = loadText(error) }
    }

    private var picker: some View {
        NavigationStack {
            List(filtered) { e in
                Button { items.append(SumItem(spec: e.spec, goal: items.last?.goal ?? 1000)); picking = false } label: { ExerciseNameLabel(name: e.nameRu, aliases: e.aliases, query: query) }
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
                    Text("\(tr("сделано")) \(done) · \(tr("подходов")) \(sets.count) · \(restText(Int(now.timeIntervalSince(lastAt))))")
                        .font(.footnote.weight(.semibold)).foregroundStyle(T.textSecondary).accessibilityIdentifier("vol-stat")
                }.padding(.horizontal, 16).padding(.top, 8)
                HStack(spacing: 8) {
                    TextField(tr("сколько"), text: $draft).keyboardType(.numberPad).multilineTextAlignment(.center).focused($typing)
                        .onChange(of: typing) { _, on in   // нажали — вписывают новое число, ушли без числа — вернулось прошлое
                            if on { draft = "" } else if draft.isEmpty { offerLast() }
                        }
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
                            Text(restText(s.restSec)).font(.caption).foregroundStyle(T.textSecondary)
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
        rest = SumCarry.all()
        if let d = UserDefaults.standard.data(forKey: Self.draftKey), let v = try? JSONDecoder().decode(VolumeDraft.self, from: d), !v.sets.isEmpty, v.owner == nil || v.owner == TokenStore.account {
            pickedId = v.exerciseId; pickedName = v.name; goal = v.goal; sets = v.sets
            startedAt = Date(timeIntervalSince1970: v.startedAt); clientKey = v.clientKey; started = true; offerLast()
        }
        if items.isEmpty {
            let old = UserDefaults.standard.data(forKey: Self.setupKey).flatMap { try? JSONDecoder().decode(SumSetup.self, from: $0) } ?? SumSetup()
            items = old.items
            async let w = Self.routines("WARMUP", old.warm)
            async let c = Self.routines("COOLDOWN", old.cool)
            (warm, cool) = await (w, c)
        }
        guard pool.isEmpty else { return }
        pool = ((try? await API.shared.exerciseCatalog()) ?? []).filter {
            $0.exerciseType == "REPS" && !["BREATHING", "VOCAL", "EYES"].contains($0.category)
        }.sorted { $0.nameRu < $1.nameRu }
    }
    private func add() {
        guard let n = Int(draft), n > 0, !saved else { return }
        sets.append(VolumeSet(reps: n, at: Date().timeIntervalSince1970, restSec: max(0, Int(Date().timeIntervalSince(lastAt)))))
        typing = false; offerLast(); persist()
    }
    private func offerLast() { draft = sets.last.map { String($0.reps) } ?? "" }
    private func remove(_ i: Int) { guard !saved, sets.indices.contains(i) else { return }; sets.remove(at: i); if !typing { offerLast() }; persist() }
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
