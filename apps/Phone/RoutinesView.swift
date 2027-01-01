import SwiftUI

// Разминки и практики (перенос /routines, /practice/[type], /vocal, /routine/[id]): наборы упражнений по таймеру.

struct RoutineRow: Decodable, Identifiable, Hashable {
    let id: String, name: String, subgroup: String
    let items: Int, totalSec: Int
    let isDefault: Bool
}
struct RoutineExercise: Decodable, Identifiable, Hashable {
    let id: String, name: String, type: String, description: String, tips: String
    let durationSec: Int
    let perSide: Bool
    let reps: Int?, repsOnly: Bool?   // приседания: повторы вместо секунд
}
struct RoutineDetail: Decodable {
    let id: String, type: String, name: String
    let totalSec: Int
    let own: Bool?   // свой набор: его можно удалить (старый сервер поля не присылает)
    let items: [RoutineExercise]
}
private struct HubReply: Decodable { let counts: [String: Int] }

extension API {
    func routineCounts() async throws -> [String: Int] { try JSONDecoder().decode(HubReply.self, from: try await get("v1/routines")).counts }
    func routines(type: String) async throws -> [RoutineRow] { try JSONDecoder().decode([RoutineRow].self, from: try await get("v1/routines/by-type/\(type)")) }
    func routine(_ id: String) async throws -> RoutineDetail { try JSONDecoder().decode(RoutineDetail.self, from: try await get("v1/routines/\(id)")) }
    func routinePlanData(id: String) async throws -> Data { try await send("GET", "v1/routines/\(id)/plan", body: nil) }
}

enum Practice: String, CaseIterable, Identifiable {
    case morning, breathing, vocal, warmup, cooldown, stretch, antistress, eyes
    var id: String { rawValue }
    var type: String { rawValue.uppercased() }
    var title: String {
        switch self {
        case .morning: tr("Утренняя гимнастика"); case .breathing: tr("Дыхательная гимнастика"); case .vocal: tr("Вокальные упражнения")
        case .warmup: tr("Разминка"); case .cooldown: tr("Заминка"); case .stretch: tr("Растяжка"); case .antistress: tr("Антистресс"); case .eyes: tr("Фитнес для глаз")
        }
    }
    var sub: String {
        switch self {
        case .morning: tr("Бодрая зарядка на всё тело — проснуться и размяться за 5–10 минут")
        case .breathing: tr("Стрельникова, Бутейко, Вилунас, бодифлекс, йога и др.")
        case .vocal: tr("Распевки и упражнения по типам голоса")
        case .warmup: tr("Наборы для разогрева перед тренировкой")
        case .cooldown: tr("Восстановление и расслабление после нагрузки")
        case .stretch: tr("Базовые комплексы растяжки — всё тело, верх, ноги, спина")
        case .antistress: tr("Успокоение, релаксация и снятие напряжения")
        case .eyes: tr("Гимнастика для глаз — снять усталость, укрепить зрение")
        }
    }
    var icon: String {
        switch self {
        case .morning: "sun.max"; case .breathing: "wind"; case .vocal: "mic"; case .warmup: "flame"
        case .cooldown: "snowflake"; case .stretch: "figure.flexibility"; case .antistress: "leaf"; case .eyes: "eye"
        }
    }
    var colors: [Color] {
        switch self {
        case .morning: [.orange, .red]; case .breathing: [.green, Color(red: 0.04, green: 0.56, blue: 0.29)]; case .vocal: [.purple, .indigo]
        case .warmup: [Color(red: 1, green: 0.69, blue: 0.3), .orange]; case .cooldown: [.cyan, .blue]; case .stretch: [.pink, .red]
        case .antistress: [.blue, .indigo]; case .eyes: [.mint, .teal]
        }
    }
    func count(_ n: Int, voices: Int) -> String {
        if self == .vocal { return "\(voices) \(ruPlural(voices, tr("тип голоса"), tr("типа голоса"), tr("типов голоса")))" }
        let one = (self == .morning || self == .stretch)
        return "\(n) " + (one ? ruPlural(n, tr("комплекс"), tr("комплекса"), tr("комплексов")) : ruPlural(n, tr("набор"), tr("набора"), tr("наборов")))
    }
}

func ruPlural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    if n % 10 == 1 && n % 100 != 11 { return one }
    if (2...4).contains(n % 10) && !(12...14).contains(n % 100) { return few }
    return many
}

struct RoutinesHubView: View {
    @ObservedObject var m: Model
    var list: [Practice] = Practice.allCases
    var title = tr("Разминки и практики")
    @State private var counts: [String: Int] = [:]
    @State private var error = ""
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption) }
                ForEach(list) { p in
                    NavigationLink { PracticeListView(m: m, practice: p) } label: {
                        HStack(spacing: 16) {
                            Image(systemName: p.icon).font(.system(size: 26)).foregroundStyle(T.onAccent).frame(width: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p.title).font(.system(size: 17, weight: .heavy)).foregroundStyle(T.onAccent)
                                Text(p.count(counts[p.type] ?? 0, voices: counts["VOCAL_VOICES"] ?? 0)).font(.system(size: 13)).foregroundStyle(T.onAccent.opacity(0.8))
                            }
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.onAccent)
                        }.padding(18).background(LinearGradient(colors: p.colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain).accessibilityIdentifier("practice-\(p.rawValue)")
                }
            }.padding(16)
        }
        .background(T.bg.ignoresSafeArea()).navigationTitle(title).navigationBarTitleDisplayMode(.large)
        .task { do { counts = try await API.shared.routineCounts() } catch { self.error = loadText(error) } }
    }
}

enum Voices {
    static let order = ["soprano-coloratura", "soprano-lyric", "soprano-dramatic", "mezzo", "contralto", "countertenor", "tenor-lyric", "tenor-dramatic", "baritone", "bass-baritone", "bass", "child-soprano", "treble", "child-alto", "beginner", "speech", "recovery", "range-ext"]
    static var names: [String: String] { ["soprano-coloratura": tr("Сопрано колоратурное"), "soprano-lyric": tr("Сопрано лирическое"), "soprano-dramatic": tr("Сопрано драматическое"), "mezzo": tr("Меццо-сопрано"), "contralto": tr("Контральто (альт)"), "countertenor": tr("Контртенор"), "tenor-lyric": tr("Тенор лирический"), "tenor-dramatic": tr("Тенор драматический"), "baritone": tr("Баритон"), "bass-baritone": tr("Бас-баритон"), "bass": tr("Бас"), "child-soprano": tr("Детское сопрано"), "treble": tr("Дискант (мальчики)"), "child-alto": tr("Детский альт"), "beginner": tr("Начинающим"), "speech": tr("Развитие речи и дикции"), "recovery": tr("Восстановление голоса"), "range-ext": tr("Расширение диапазона")] }
}

/// Избранные наборы — на телефоне, как в старом приложении (`turnik_routine_fav`): сердечко в списке и в наборе, избранные идут первыми.
enum RoutineFavs {
    static let key = "routineFav"
    static func all(_ raw: String) -> Set<String> { Set(raw.split(separator: ",").map(String.init)) }
    static func toggled(_ raw: String, _ id: String) -> String {
        var s = all(raw); if s.contains(id) { s.remove(id) } else { s.insert(id) }
        return s.sorted().joined(separator: ",")
    }
}

private struct FavHeart: View {
    let id: String
    @AppStorage(RoutineFavs.key) private var favs = ""
    var body: some View {
        let on = RoutineFavs.all(favs).contains(id)
        Button { favs = RoutineFavs.toggled(favs, id) } label: {
            Image(systemName: on ? "heart.fill" : "heart").foregroundStyle(on ? Color(red: 1, green: 0.3, blue: 0.43) : T.textSecondary)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(on ? tr("Убрать из избранного") : tr("В избранное"))
        .accessibilityIdentifier("fav-routine-\(id)")
    }
}

struct PracticeListView: View {
    @ObservedObject var m: Model
    let practice: Practice
    @State private var rows: [RoutineRow] = []
    @State private var mine: [RoutineRow] = []
    @State private var building = false
    @State private var loaded = false
    @State private var error = ""
    @AppStorage(RoutineFavs.key) private var favs = ""

    /// Свои наборы бывают только у разминки и заминки (как в старом приложении).
    private var canBuild: Bool { practice == .warmup || practice == .cooldown }

    private func load() async {
        do {
            rows = try await API.shared.routines(type: practice.type)
            mine = canBuild ? try await API.shared.ownRoutines(type: practice.type) : []
            error = ""
        } catch { self.error = loadText(error) }
        loaded = true
    }

    private func link(_ r: RoutineRow) -> some View {
        HStack(spacing: 4) {
            NavigationLink { RoutineDetailView(m: m, id: r.id, onDeleted: { Task { await load() } }) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.name + (r.isDefault ? " ★" : "")).font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                    Text(tf("%@ упр. · %@ мин", r.items, max(1, (r.totalSec + 30) / 60))).font(.caption).foregroundStyle(T.textSecondary)
                }
            }.accessibilityIdentifier("routine-\(r.name)")
            FavHeart(id: r.id)
        }.listRowBackground(T.surface)
    }

    /// Избранные — наверх, порядок внутри сохраняется.
    private func favFirst(_ list: [RoutineRow]) -> [RoutineRow] {
        let f = RoutineFavs.all(favs)
        return list.filter { f.contains($0.id) } + list.filter { !f.contains($0.id) }
    }

    private var groups: [(String, [RoutineRow])] {
        guard practice == .vocal else { return [("", rows)] }
        let by = Dictionary(grouping: rows, by: { $0.subgroup })
        let known = Voices.order.filter { by[$0] != nil }
        let rest = by.keys.filter { !Voices.order.contains($0) }.sorted()
        return (known + rest).map { ($0, by[$0] ?? []) }
    }

    var body: some View {
        List {
            Text(practice.sub).font(.subheadline).foregroundStyle(T.textSecondary).listRowBackground(Color.clear)
            if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear) }
            if canBuild {
                Button { building = true } label: { Label(tr("Свой набор"), systemImage: "plus.circle.fill").font(.system(size: 16, weight: .bold)) }
                    .listRowBackground(T.surface).accessibilityIdentifier("rb-open")
                if !mine.isEmpty { Section(tr("Мои наборы")) { ForEach(favFirst(mine)) { link($0) } } }
            }
            ForEach(groups, id: \.0) { g in
                Section(g.0.isEmpty ? (canBuild && !mine.isEmpty ? tr("Готовые наборы") : "") : (Voices.names[g.0] ?? g.0)) {
                    ForEach(favFirst(g.1)) { link($0) }
                }
            }
            if loaded && rows.isEmpty && error.isEmpty { Text("—").foregroundStyle(T.textSecondary).listRowBackground(Color.clear) }
        }
        .scrollContentBackground(.hidden).background(T.bg).navigationTitle(practice.title).navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(isPresented: $building) { RoutineBuilderView(type: practice.type) { Task { await load() } } }
    }
}

struct RoutineDetailView: View {
    @ObservedObject var m: Model
    let id: String
    var onDeleted: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var d: RoutineDetail?
    @State private var error = ""
    @State private var open: RoutineExercise?
    @State private var confirmDelete = false

    var body: some View {
        List {
            if let d {
                Text(tf("%@ упр. · %@ мин", d.items.count, max(1, (d.totalSec + 30) / 60))).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("routine-summary")
                ForEach(d.items) { it in
                    Button { open = it } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(it.name).font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                                Text((it.repsOnly == true ? "× \(it.reps ?? 10)" : tf("%@ сек", it.durationSec)) + (it.perSide ? tr(" · на каждую сторону") : "")).font(.caption).foregroundStyle(T.textSecondary)
                            }
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
                        }
                    }.listRowBackground(T.surface).accessibilityIdentifier("ritem-\(it.name)")
                }
                Button {
                    Task { do { try await startRoutine(m, id: id, title: d.name) } catch { self.error = loadText(error) } }
                } label: {
                    Text(tr("НАЧАТЬ")).font(.system(size: 16, weight: .heavy)).frame(maxWidth: .infinity).padding(.vertical, 6)
                }.listRowBackground(T.accent).foregroundStyle(T.onAccent).disabled(d.items.isEmpty).accessibilityIdentifier("routine-start")
                if d.own == true {
                    Button(role: .destructive) { confirmDelete = true } label: { Text(tr("Удалить набор")).frame(maxWidth: .infinity) }
                        .listRowBackground(T.surface).accessibilityIdentifier("routine-delete")
                }
            } else if error.isEmpty { ProgressView().listRowBackground(Color.clear) }
            if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear).accessibilityIdentifier("routine-error") }
        }
        .scrollContentBackground(.hidden).background(T.bg).navigationTitle(d?.name ?? tr("Набор")).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { FavHeart(id: id) } }
        .task { do { d = try await API.shared.routine(id) } catch { self.error = loadText(error) } }
        .confirmationDialog(tr("Удалить набор?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Удалить"), role: .destructive) {
                Task { do { try await API.shared.deleteRoutine(id: id); onDeleted(); dismiss() } catch { self.error = errorText(error) } }
            }.accessibilityIdentifier("routine-delete-confirm")
            Button(tr("Отмена"), role: .cancel) {}
        }
        .sheet(item: $open) { it in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if it.perSide { Text(tr("↔ На каждую сторону (лево + право)")).foregroundStyle(T.warnText).font(.subheadline.bold()) }
                        if !it.description.isEmpty { Text(it.description).accessibilityIdentifier("ritem-description") }
                        if !it.tips.isEmpty { Text(it.tips).font(.footnote).foregroundStyle(T.textSecondary) }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }.navigationTitle(it.name).navigationBarTitleDisplayMode(.inline).background(T.bg)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { open = nil } } }
            }
        }
    }
}

@MainActor func startRoutine(_ m: Model, id: String, title: String) async throws {
    m.wakeWatch()
    let d = try await API.shared.routinePlanData(id: id)
    try m.launch(d, title: title) { try? await startRoutine(m, id: id, title: title) }
}
