import SwiftUI

struct CardOption: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let totalSec: Int
    let items: Int
    let isDefault: Bool
}

struct CardPhase: Decodable {
    var include: Bool
    var selected: String?
    let options: [CardOption]
}

struct CardItem: Decodable, Identifiable {
    struct Ex: Decodable { let nameRu: String; let nameEn: String? }
    let id: String
    let exercise: Ex
    let sets: Int?
    let reps: Int?
    let durationSec: Int?
    var line: String {
        let s = max(sets ?? 1, 1)
        if let d = durationSec, d > 0, reps == nil || reps == 0 { return s > 1 ? "\(s) × \(d) \(tr("с"))" : "\(d) \(tr("с"))" }
        if let r = reps, r > 0 { return s > 1 ? "\(s) × \(r)" : "× \(r)" }
        return ""
    }
}

struct CardData: Decodable {
    let name: String
    let cycles: Int
    let cycleRestSec: Int
    let main: [CardItem]
    var warmup: CardPhase
    var cooldown: CardPhase
    let hasVersion: Bool
}

/// Карточка тренировки перед стартом: разминка и заминка уже выбраны так, как человек делал раньше.
struct WorkoutCardView: View {
    let target: CardTarget
    @ObservedObject var m: Model
    @Environment(\.dismiss) private var dismiss
    @State private var card: CardData?
    @State private var error = ""
    @State private var starting = false
    // Свой отдых: пока выключен, берётся из тренировки. Выбор помним между запусками.
    @AppStorage("rest.between") private var restBetween = -1   // -1 — как в тренировке

    var body: some View {
        NavigationStack {
            Group {
                if let c = card { content(c) }
                else if error.isEmpty { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                else { errorView }
            }
            .background(T.bg)
            .navigationTitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(tr("Закрыть")) { dismiss() }.accessibilityIdentifier("card-close") } }
        }
        .task { await load() }
    }

    private var errorView: some View {
        VStack(spacing: 12) {
            Text(error).foregroundStyle(T.textSecondary).multilineTextAlignment(.center)
            Button(tr("Повторить")) { error = ""; Task { await load() } }
        }.padding()
    }

    private func content(_ c: CardData) -> some View {
        List {
            Section {
                LabeledContent(tr("Круги"), value: "\(c.cycles)")
                if c.hasVersion { Label(tr("Ваша сохранённая версия"), systemImage: "bookmark.fill").foregroundStyle(T.accent).font(.footnote) }
            }.listRowBackground(T.surface)
            Section {
                HStack {
                    Text(tr("Отдых между упражнениями"))
                    Spacer()
                    Menu {
                        Picker(tr("Отдых"), selection: $restBetween) {
                            Text(tr("Как в тренировке")).tag(-1)
                            ForEach([0, 15, 30, 45, 60, 90, 120, 180], id: \.self) { v in Text(v == 0 ? tr("Без отдыха") : "\(v) \(tr("с"))").tag(v) }
                        }
                    } label: {
                        Text(restBetween < 0 ? tr("как в тренировке") : restBetween == 0 ? tr("без отдыха") : "\(restBetween) \(tr("с"))")
                            .foregroundStyle(T.accent)
                    }.accessibilityIdentifier("card-rest-between")
                }.font(.subheadline)
            }.listRowBackground(T.surface)
            phaseSection(tr("Разминка"), id: "warmup", binding: Binding(get: { card?.warmup ?? c.warmup }, set: { card?.warmup = $0 }))
            Section(tr("Основная часть")) {
                ForEach(c.main) { it in
                    HStack { Text(it.exercise.nameRu); Spacer(); Text(it.line).foregroundStyle(T.textSecondary).monospacedDigit() }
                }
            }.listRowBackground(T.surface)
            phaseSection(tr("Заминка"), id: "cooldown", binding: Binding(get: { card?.cooldown ?? c.cooldown }, set: { card?.cooldown = $0 }))
        }
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("card-list")
        .safeAreaInset(edge: .bottom) {
            // Кнопка старта всегда на виду, а не в конце длинного списка.
            VStack(spacing: 6) {
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(T.heart).multilineTextAlignment(.center) }
                Button { Task { await start() } } label: {
                    Text(starting ? tr("Загрузка…") : tr("Начать тренировку")).font(.title3.weight(.bold)).frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent).tint(T.accent).disabled(starting || c.main.isEmpty)
                .accessibilityIdentifier("card-start")
            }
            .padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
        }
    }

    @ViewBuilder private func phaseSection(_ title: String, id: String, binding: Binding<CardPhase>) -> some View {
        let p = binding.wrappedValue
        Section(title) {
            if p.options.isEmpty {
                Text(tr("Нет наборов")).foregroundStyle(T.textSecondary)
            } else {
                Toggle(tr("Включить"), isOn: binding.include).tint(T.accent).accessibilityIdentifier("card-\(id)-toggle")
                if p.include {
                    Picker(tr("Набор"), selection: binding.selected) {
                        ForEach(p.options) { o in Text("\(o.name) · \(o.totalSec / 60 > 0 ? "\(o.totalSec / 60) \(tr("мин"))" : "\(o.totalSec) \(tr("с"))")").tag(Optional(o.id)) }
                    }
                    .pickerStyle(.navigationLink).accessibilityIdentifier("card-\(id)-picker")
                }
            }
        }.listRowBackground(T.surface)
    }

    private func load() async {
        do { card = try JSONDecoder().decode(CardData.self, from: try await API.shared.cardData(id: target.id)) }
        catch { self.error = error.localizedDescription }
    }

    private func start() async {
        guard let c = card else { return }
        starting = true; defer { starting = false }
        func pick(_ p: CardPhase) -> String { (!p.include || p.selected == nil) ? "none" : p.selected! }
        do {
            var d = try await API.shared.startPlanData(id: target.id, warmup: pick(c.warmup), cooldown: pick(c.cooldown))
            if restBetween >= 0 { d = Self.applyRest(d, between: restBetween) }
            m.planTitle = target.title
            guard m.install(planData: d, broadcast: true) else { throw NSError(domain: "turnik", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("план не разобран")]) }
            m.cardTarget = nil
            m.act(.started)
        } catch { self.error = error.localizedDescription }
    }

    /// Свой отдых между упражнениями основной части; отдых между кругами остаётся как в тренировке.
    static func applyRest(_ data: Data, between: Int) -> Data {
        guard var o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var main = o["main"] as? [[String: Any]], !main.isEmpty else { return data }
        for i in main.indices where i < main.count - 1 {
            main[i]["restSec"] = between
            main[i]["restFixed"] = true
        }
        o["main"] = main
        o["restBetweenExerciseSec"] = between
        return (try? JSONSerialization.data(withJSONObject: o)) ?? data
    }
}
