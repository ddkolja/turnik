import SwiftUI

// Челлендж (владелец, 31.12.2026): большая цель на много дней и сколько до неё осталось.
// Сделанное считает сервер по тренировкам, отдельно отмечать ничего не нужно.

struct Challenge: Decodable, Identifiable, Hashable {
    let id: String, exerciseId: String, name: String
    let isTime: Bool
    let goal: Int, done: Int
    let endsOn: String?
    var left: Int { max(0, goal - done) }
    /// Дней до срока вместе с сегодняшним; nil — срока нет, 0 — срок вышел.
    var daysLeft: Int? {
        guard let endsOn, let end = Challenge.day.date(from: endsOn) else { return nil }
        return max(0, (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: end).day ?? 0) + 1)
    }
    static let day: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    /// Повторы числом, планка — минутами, пока их не меньше одной.
    func amount(_ v: Int) -> String { !isTime ? "\(v)" : v >= 60 ? tf("%@ мин", v / 60) : tf("%@ с", v) }
}

extension API {
    func challenges() async throws -> [Challenge] { try JSONDecoder().decode([Challenge].self, from: try await get("v1/challenges")) }
    /// Считается с начала сегодняшнего дня: сделанное сегодня до создания тоже идёт в счёт.
    func createChallenge(exerciseId: String, goal: Int, endsOn: Date?) async throws {
        var b: [String: Any] = ["exerciseId": exerciseId, "goal": goal, "startedAt": ISO8601DateFormatter().string(from: Calendar.current.startOfDay(for: Date()))]
        if let endsOn { b["endsOn"] = Challenge.day.string(from: endsOn) }
        _ = try await send("POST", "v1/challenges", body: try JSONSerialization.data(withJSONObject: b))
    }
    func deleteChallenge(_ id: String) async throws { _ = try await send("DELETE", "v1/challenges/\(id)", body: nil) }
}

/// Челленджи на «Прогрессе» и на странице тренировок. `compact` — там показываются только идущие, без кнопки «Новый».
struct ChallengesBlock: View {
    var compact = false
    @State private var list: [Challenge] = []
    @State private var loaded = false
    @State private var adding = false
    @State private var removing: Challenge?
    @State private var error = ""

    private var shown: [Challenge] { compact ? list.filter { $0.left > 0 && $0.daysLeft != 0 } : list }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !compact {
                HStack {
                    Text(tr("Челлендж").uppercased()).font(.system(size: 12, weight: .heavy)).tracking(1.4).foregroundStyle(T.textSecondary)
                    Spacer()
                    Button { adding = true } label: { Label(tr("Новый"), systemImage: "plus").font(.system(size: 14, weight: .heavy)).foregroundStyle(T.accentText).frame(minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityIdentifier("challenge-new")
                }
                if loaded, list.isEmpty, error.isEmpty {
                    Text(tr("Большая цель на много дней: например, 10 000 отжиманий за год. Все тренировки идут в счёт сами.")).font(.system(size: 14)).foregroundStyle(T.textSecondary)
                }
            }
            ForEach(shown) { card($0) }
            if !error.isEmpty, !compact { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .turnikHistoryChanged)) { _ in Task { await load() } }
        .sheet(isPresented: $adding) { NewChallengeView { Task { await load() } } }
        .confirmationDialog(tr("Удалить челлендж?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button(tr("Удалить"), role: .destructive) {
                if let c = removing { Task { do { try await API.shared.deleteChallenge(c.id); await load() } catch { self.error = errorText(error) } } }
                removing = nil
            }.accessibilityIdentifier("challenge-delete-ok")
            Button(tr("Отмена"), role: .cancel) { removing = nil }
        } message: { Text(tr("Тренировки останутся в дневнике.")) }
    }

    private func load() async {
        do { list = try await API.shared.challenges(); error = "" } catch { if !Task.isCancelled { self.error = loadText(error) } }
        loaded = true
    }

    private func card(_ c: Challenge) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(c.name).font(.system(size: 17, weight: .bold)).lineLimit(2)
                Spacer(minLength: 8)
                if !compact {
                    Button { removing = c } label: { Image(systemName: "trash").font(.system(size: 14)).foregroundStyle(T.textSecondary).frame(width: 44, height: 32).contentShape(Rectangle()) }
                        .buttonStyle(.plain).accessibilityLabel(tr("Удалить челлендж")).accessibilityIdentifier("challenge-delete")
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if c.left == 0 { Text(tr("Цель взята")).font(.display(28)).foregroundStyle(T.good) }
                else {
                    Text(c.amount(c.left)).font(.display(compact ? 28 : 40)).monospacedDigit().accessibilityIdentifier("challenge-left")
                    Text(tr("осталось")).font(.system(size: 14, weight: .semibold)).foregroundStyle(T.textSecondary)
                }
            }
            ProgressView(value: Double(min(c.done, c.goal)), total: Double(max(1, c.goal))).tint(c.left == 0 ? T.good : T.accent)
            Text(facts(c)).font(.system(size: 13)).monospacedDigit().foregroundStyle(T.textSecondary)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).designCard(radius: 18).accessibilityElement(children: .contain)
    }

    private func facts(_ c: Challenge) -> String {
        var p = [tf("сделано %@ из %@", c.amount(c.done), c.amount(c.goal))]
        if c.left > 0, let d = c.daysLeft {
            p.append(d == 0 ? tr("срок вышел") : tf("%@ %@, по %@ в день", d, plural(d, tr("день"), tr("дня"), tr("дней")), c.amount((c.left + d - 1) / d)))
        }
        return p.joined(separator: " · ")
    }
}

struct NewChallengeView: View {
    var onCreated: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var exercise: ExerciseRow?
    @State private var goal = ""
    @State private var limited = true
    @State private var end = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    @State private var picking = false
    @State private var saving = false
    @State private var error = ""

    private var time: Bool { exercise?.exerciseType == "TIME" }
    private var total: Int { min(time ? 100_000 : 10_000_000, Int(goal) ?? 0) * (time ? 60 : 1) }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Упражнение")) {
                    Button { picking = true } label: { HStack { Text(exercise?.nameRu ?? tr("Выбрать упражнение")).foregroundStyle(exercise == nil ? T.accentText : T.text); Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary) } }
                        .accessibilityIdentifier("challenge-exercise")
                }
                Section(time ? tr("Сколько минут всего") : tr("Сколько раз всего")) {
                    TextField(time ? "300" : "10000", text: $goal).keyboardType(.numberPad).font(.system(size: 28, weight: .heavy)).accessibilityIdentifier("challenge-goal")
                        .onChange(of: goal) { _, v in goal = String(v.filter(\.isNumber).prefix(8)) }
                }
                Section {
                    Toggle(tr("Есть срок"), isOn: $limited).tint(T.accent).accessibilityIdentifier("challenge-limited")
                    if limited { DatePicker(tr("До"), selection: $end, in: Date()..., displayedComponents: .date).accessibilityIdentifier("challenge-end") }
                } footer: { Text(tr("Считается с сегодняшнего дня, по всем тренировкам с этим упражнением.")) }
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("challenge-error") }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Новый челлендж")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Начать")) { Task { await save() } }.disabled(exercise == nil || total < 1 || saving).accessibilityIdentifier("challenge-save") }
            }
            .sheet(isPresented: $picking) { ExercisePicker { exercise = $0 } }
        }
    }

    private func save() async {
        guard let e = exercise else { return }
        saving = true; defer { saving = false }
        do { try await API.shared.createChallenge(exerciseId: e.id, goal: total, endsOn: limited ? end : nil); onCreated(); dismiss() } catch { self.error = errorText(error) }
    }
}
