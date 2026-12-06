import SwiftUI

/// Выбор тренировки на часах без телефона: список с поиском (по названию, упражнениям и мышцам — как на телефоне), карточка, старт.
struct WatchLibrary: View {
    @ObservedObject var m: Model
    @State private var rows: [Net.Workout] = []
    @State private var query = ""
    @State private var section = "all"
    @State private var error = ""
    @State private var loaded = false
    @State private var signedIn = Net.signedIn

    var body: some View {
        Group {
            if !signedIn {
                VStack(spacing: 6) {
                    Image(systemName: "iphone.and.arrow.forward").font(.title3).foregroundStyle(T.accent)
                    Text(tr("Откройте Turnik на телефоне и войдите — часы подхватят вход")).font(.footnote).multilineTextAlignment(.center)
                    Text(m.state.status == .idle ? tr("Тренировка не начата") : tr("Тренировка закрыта")).font(.caption2).foregroundStyle(T.dim).accessibilityIdentifier("status")
                }.padding()
            } else {
                List {
                    Text(m.state.status == .idle ? tr("Тренировка не начата") : tr("Тренировка закрыта")).font(.caption2).foregroundStyle(T.dim)
                        .accessibilityIdentifier("status").listRowBackground(Color.clear)
                    Picker(tr("Раздел"), selection: $section) {
                        Text(tr("Все")).tag("all"); Text(tr("Избранное")).tag("fav"); Text(tr("Мои")).tag("mine")
                    }.accessibilityIdentifier("watch-section")
                    if query.isEmpty && section == "all" { WatchCatalogLinks(m: m) }
                    ForEach(rows) { w in
                        NavigationLink { WatchCard(m: m, workout: w) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.nameRu).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                                HStack(spacing: 3) {
                                    if w.favorite { Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(T.heart) }
                                    if w.own { Text(tr("МОЯ")).font(.system(size: 8, weight: .black)).foregroundStyle(T.good) }
                                    Text("\(w.durationMinutes) \(tr("мин")) · \(w.mainCount) \(tr("упр."))").font(.caption2).foregroundStyle(T.dim)
                                }
                            }
                        }.accessibilityIdentifier("watch-workout-\(w.id)")
                    }
                    if loaded && rows.isEmpty && error.isEmpty { Text(tr("Ничего не найдено")).foregroundStyle(T.dim) }
                    if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
                }
                .searchable(text: $query)
                .task(id: "\(query)|\(section)") { await load() }
                .refreshable { await load() }
            }
        }
        .navigationTitle("Turnik")
        .onReceive(NotificationCenter.default.publisher(for: .turnikAuthChanged)) { _ in signedIn = Net.signedIn }
    }

    private func load() async {
        try? await Task.sleep(nanoseconds: 250_000_000)   // не дёргать сервер на каждую букву
        if Task.isCancelled { return }
        do { rows = try await Net.workouts(query: query, favorites: section == "fav", mine: section == "mine"); error = "" }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        loaded = true
    }
}

/// Карточка на часах: что в тренировке, разминка и заминка (уже выбраны, как делали раньше), старт.
struct WatchCard: View {
    @ObservedObject var m: Model
    let workout: Net.Workout
    @State private var card: Card?
    @State private var warm = true
    @State private var cool = true
    @State private var fav = false
    @State private var error = ""
    @State private var starting = false

    struct Card: Decodable {
        struct Item: Decodable, Identifiable { struct Ex: Decodable { let nameRu: String }; let id: String; let exercise: Ex; let sets: Int?; let reps: Int?; let durationSec: Int? }
        struct Phase: Decodable { let include: Bool; let selected: String?; let options: [Opt] }
        struct Opt: Decodable { let id: String; let name: String }
        let cycles: Int; let main: [Item]; let warmup: Phase; let cooldown: Phase
        let format: String?; let durationMinutes: Int?; let difficulty: Int?; let description: String?
    }

    var body: some View {
        List {
            if let c = card {
                Button { Task { await start(c) } } label: {
                    Text(starting ? tr("Загрузка…") : tr("Старт")).font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity)
                }.tint(T.accent).buttonStyle(.borderedProminent).disabled(starting || c.main.isEmpty).accessibilityIdentifier("watch-start")
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(watchFormatName(c.format ?? workout.workoutType)).font(.system(size: 10, weight: .bold)).foregroundStyle(T.accent)
                        Text("\(c.durationMinutes ?? workout.durationMinutes) \(tr("мин")) · \(c.main.count) \(tr("упр.")) · \(c.difficulty ?? workout.difficulty) ★")
                            .font(.system(size: 10)).foregroundStyle(T.dim)
                    }
                    Spacer(minLength: 2)
                    Button {
                        let on = !fav
                        fav = on   // сразу отзывается, как на телефоне; ответ сервера уточнит
                        haptic(.click)
                        Task { if let v = try? await Net.toggleFavorite(workoutId: workout.id) { fav = v } else { fav = !on } }
                    } label: {
                        Image(systemName: fav ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(fav ? T.heart : T.dim)
                    }.buttonStyle(.borderless).accessibilityIdentifier("watch-fav")
                }
                if let d = c.description, !d.isEmpty { Text(d).font(.system(size: 10)).foregroundStyle(T.dim).lineLimit(4) }
                if !c.warmup.options.isEmpty { Toggle(tr("Разминка"), isOn: $warm).tint(T.accent).accessibilityIdentifier("watch-warm") }
                if !c.cooldown.options.isEmpty { Toggle(tr("Заминка"), isOn: $cool).tint(T.accent).accessibilityIdentifier("watch-cool") }
                if c.cycles > 1 { LabeledContent(tr("Круги"), value: "\(c.cycles)") }
                ForEach(c.main) { it in
                    HStack { Text(it.exercise.nameRu).font(.caption).lineLimit(2); Spacer(minLength: 2); Text(line(it)).font(.caption2).foregroundStyle(T.dim) }
                }
            } else if error.isEmpty { ProgressView() }
            if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
        }
        .navigationTitle(workout.nameRu)
        .task {
            fav = workout.favorite
            do {
                let c = try JSONDecoder().decode(Card.self, from: try await Net.card(id: workout.id))
                warm = c.warmup.include; cool = c.cooldown.include; card = c
            } catch { self.error = error.localizedDescription }
        }
    }

    private func line(_ it: Card.Item) -> String {
        let s = max(it.sets ?? 1, 1)
        let v = (it.durationSec ?? 0) > 0 && (it.reps ?? 0) == 0 ? "\(it.durationSec ?? 0) \(tr("с"))" : "\(it.reps ?? 0)"
        return s > 1 ? "\(s)×\(v)" : v
    }

    private func start(_ c: Card) async {
        starting = true; defer { starting = false }
        let w = (warm && c.warmup.include) ? (c.warmup.selected ?? "none") : "none"
        let k = (cool && c.cooldown.include) ? (c.cooldown.selected ?? "none") : "none"
        do {
            let d = try await Net.startPlan(id: workout.id, warmup: w, cooldown: k)
            m.planTitle = workout.nameRu
            guard m.install(planData: d, broadcast: true) else { throw Net.Failure(status: 0) }
            m.act(.started)
        } catch { self.error = error.localizedDescription }
    }
}
