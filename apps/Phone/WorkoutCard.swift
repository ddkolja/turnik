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
    @AppStorage("rest.custom") private var restCustom = false
    @AppStorage("rest.between") private var restBetween = 60
    @AppStorage("rest.cycle") private var restCycle = 120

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
            Section(tr("Отдых")) {
                Toggle(tr("Свой отдых"), isOn: $restCustom).tint(T.accent).accessibilityIdentifier("card-rest-toggle")
                if restCustom {
                    Stepper(value: $restBetween, in: 0...300, step: 5) {
                        LabeledContent(tr("Между упражнениями"), value: "\(restBetween) \(tr("с"))")
                    }.accessibilityIdentifier("card-rest-between")
                    if c.cycles > 1 {
                        Stepper(value: $restCycle, in: 0...600, step: 15) {
                            LabeledContent(tr("Между кругами"), value: "\(restCycle) \(tr("с"))")
                        }.accessibilityIdentifier("card-rest-cycle")
                    }
                } else {
                    Text(tr("Как задано в тренировке")).font(.footnote).foregroundStyle(T.textSecondary)
                }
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
            if restCustom { d = Self.applyRest(d, between: restBetween, cycle: restCycle) }
            m.planTitle = target.title
            guard m.install(planData: d, broadcast: true) else { throw NSError(domain: "turnik", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("план не разобран")]) }
            m.cardTarget = nil
            m.act(.started)
        } catch { self.error = error.localizedDescription }
    }

    /// Свой отдых: у упражнений основной части — «между», у последнего в круге — «между кругами».
    static func applyRest(_ data: Data, between: Int, cycle: Int) -> Data {
        guard var o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var main = o["main"] as? [[String: Any]], !main.isEmpty else { return data }
        for i in main.indices {
            main[i]["restSec"] = i == main.count - 1 ? cycle : between
            main[i]["restFixed"] = true
        }
        o["main"] = main
        o["restBetweenExerciseSec"] = between
        o["cycleRestSec"] = cycle
        return (try? JSONSerialization.data(withJSONObject: o)) ?? data
    }
}
