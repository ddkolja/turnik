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
            phaseSection(tr("Разминка"), id: "warmup", binding: Binding(get: { card?.warmup ?? c.warmup }, set: { card?.warmup = $0 }))
            Section(tr("Основная часть")) {
                ForEach(c.main) { it in
                    HStack { Text(it.exercise.nameRu); Spacer(); Text(it.line).foregroundStyle(T.textSecondary).monospacedDigit() }
                }
            }.listRowBackground(T.surface)
            phaseSection(tr("Заминка"), id: "cooldown", binding: Binding(get: { card?.cooldown ?? c.cooldown }, set: { card?.cooldown = $0 }))
            Section {
                Button { Task { await start() } } label: {
                    Text(starting ? tr("Загрузка…") : tr("Начать")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(T.accent).disabled(starting || c.main.isEmpty)
                .accessibilityIdentifier("card-start")
                if !error.isEmpty { Text(error).font(.footnote).foregroundStyle(T.heart) }
            }.listRowBackground(Color.clear)
        }
        .scrollContentBackground(.hidden)
        .accessibilityIdentifier("card-list")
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
            let d = try await API.shared.startPlanData(id: target.id, warmup: pick(c.warmup), cooldown: pick(c.cooldown))
            m.planTitle = target.title
            guard m.install(planData: d, broadcast: true) else { throw NSError(domain: "turnik", code: 1, userInfo: [NSLocalizedDescriptionKey: tr("план не разобран")]) }
            m.cardTarget = nil
            m.act(.started)
        } catch { self.error = error.localizedDescription }
    }
}
