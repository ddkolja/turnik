import SwiftUI
import TurnikEngine

// Упражнения (перенос раздела «Упражнения» старого приложения): каталог с поиском по словам, разделы практик,
// фильтр по мышцам, раскрывающиеся карточки, избранное, свои упражнения.

struct ExerciseItem: Decodable, Identifiable, Hashable {
    let id: String
    let nameRu: String
    let nameEn: String
    let nameRuAlt: String?
    let nameEnAlt: String?
    let aliases: String?
    let category: String
    let muscleGroupPrimary: String
    let muscleGroupsSecondary: [String]
    let difficulty: Int
    let exerciseType: String
    let defaultReps: Int?
    let defaultDurationSec: Int?
    let ownerUserId: String?
    let descriptionRu: String
    let imageUrls: [String]
    let isWeighted: Bool?
    let variantGroup: String?
    let variantLabel: String?
    let perSide: Bool?
    let equipment: [String]?
    /// По нему находится записанное голосом название.
    let legacyId: String?
}

extension Array where Element == ExerciseItem {
    /// Один поиск во всех местах телефона: все названия, падежи, опечатки.
    func matching(_ q: String, minScore: Int = 1) -> [ExerciseItem] {
        ExerciseSearch.filter(self, query: q, minScore: minScore) { (name: $0.nameRu, alt: $0.altNames, desc: nil) }
    }
}
extension ExerciseItem { var similar: SimilarExercise { SimilarExercise(id: id, muscle: muscleGroupPrimary, type: exerciseType, difficulty: difficulty, variantGroup: variantGroup, equipment: [], name: nameRu) } }
extension ExerciseItem { var altNames: String { [nameRuAlt, nameEn, nameEnAlt, aliases].compactMap { $0 }.joined(separator: " ") } }

/// Название в результатах поиска; под ним — другое название, если нашлось по нему.
struct ExerciseNameLabel: View {
    let name: String
    var aliases: String?
    var query = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).foregroundStyle(T.text).multilineTextAlignment(.leading)
            if let a = ExerciseSearch.matchedAlias(query, name: name, aliases: aliases) { Text(a).font(.footnote).foregroundStyle(T.textSecondary) }
        }
    }
}

struct EquipmentRef: Decodable, Hashable { let nameRu: String }
struct ExerciseInfo: Decodable {
    let tipsRu: String?
    let videoUrl: String?
    let equipment: [EquipmentRef]
}
struct WorkoutRef: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let minutes: Int
    let format: String
}

extension API {
    func exerciseCatalog() async throws -> [ExerciseItem] { try JSONDecoder().decode([ExerciseItem].self, from: try await get("v1/exercises")) }
    /// Каталог для экрана тренировки: свежий с сервера, а без связи — последний сохранённый.
    func exerciseCatalogCached() async -> [ExerciseItem] {
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("exercises.json")
        if let d = try? await get("v1/exercises"), let all = try? JSONDecoder().decode([ExerciseItem].self, from: d) {
            try? d.write(to: file, options: .atomic)
            return all
        }
        return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([ExerciseItem].self, from: $0) } ?? []
    }
    func exerciseInfo(_ id: String) async throws -> ExerciseInfo { try JSONDecoder().decode(ExerciseInfo.self, from: try await get("v1/exercises/\(id)")) }
    func exerciseWorkouts(_ id: String) async throws -> [WorkoutRef] {
        struct R: Decodable { let workouts: [WorkoutRef] }
        return try JSONDecoder().decode(R.self, from: try await get("v1/exercises/\(id)/workouts")).workouts
    }
    func favoriteIDs(_ kind: String) async throws -> [String] {
        struct R: Decodable { let ids: [String] }
        return try JSONDecoder().decode(R.self, from: try await get("v1/favorites/\(kind)")).ids
    }
    @discardableResult func toggleFavorite(_ kind: String, id: String) async throws -> Bool {
        struct R: Decodable { let favorited: Bool }
        let body = Data(#"{"id":"\#(id)"}"#.utf8)
        return try JSONDecoder().decode(R.self, from: try await send("POST", "v1/favorites/\(kind)", body: body)).favorited
    }
    func createExercise(_ body: Data) async throws { _ = try await send("POST", "v1/exercises", body: body) }
    func mediaURL(_ path: String) -> URL? { path.hasPrefix("http") ? URL(string: path) : URL(string: path, relativeTo: base)?.absoluteURL }
}

enum ExLabels {
    static var muscles: [(String, String)] { [("CHEST", tr("Грудь")), ("BACK", tr("Спина")), ("SHOULDERS", tr("Плечи")), ("ARMS", tr("Руки")),
                                              ("CORE", tr("Пресс")), ("LEGS", tr("Ноги")), ("FULL_BODY", tr("Фуллбоди")), ("CARDIO_GROUP", tr("Кардио"))] }
    static let colors: [String: Color] = [
        "CHEST": Color(red: 1, green: 0.42, blue: 0.42), "BACK": Color(red: 0.31, green: 0.80, blue: 0.77), "SHOULDERS": Color(red: 1, green: 0.79, blue: 0.34),
        "ARMS": Color(red: 1, green: 0.62, blue: 0.95), "CORE": Color(red: 0.95, green: 0.41, blue: 0.88), "LEGS": Color(red: 0.11, green: 0.82, blue: 0.63),
        "FULL_BODY": Color(red: 1, green: 0.62, blue: 0.26), "CARDIO_GROUP": Color(red: 0.93, green: 0.33, blue: 0.32)]
    static var practices: [(String, String)] { [("BREATHING", tr("Дыхание")), ("VOCAL", tr("Вокал")), ("EYES", tr("Глаза"))] }
    static var formats: [String: String] { ["CIRCUIT": tr("Круговая"), "SETS_REPS": tr("Подходы"), "LADDER": tr("Лесенка"), "MAX_REPS": tr("На максимум"), "FOR_TIME": tr("Круговая"), "AMRAP": "AMRAP", "EMOM": "EMOM", "TABATA": tr("Табата"), "VOLUME": tr("Сумма")] }
    static func muscle(_ k: String) -> String { muscles.first { $0.0 == k }?.1 ?? k }
    static func isPractice(_ c: String) -> Bool { practices.contains { $0.0 == c } }
}

struct ExercisesView: View {
    @State private var all: [ExerciseItem] = []
    @State private var loaded = false
    @State private var error = ""
    @State private var section = "train"
    @State private var muscle = "ALL"
    @State private var query = ""
    @State private var expanded: String?
    @State private var favs: Set<String> = []
    @State private var adding = false
    @State private var complexes = false
    /// Снаряд: код; пусто — любой.
    @State private var gear = ""
    @State private var gearNames: [String: String] = [:]
    @AppStorage("ex.pictures") private var pictures = false
    @State private var opened: ExerciseItem?

    private func inSection(_ e: ExerciseItem, _ s: String) -> Bool { s == "train" ? !ExLabels.isPractice(e.category) : e.category == s }
    private var sectionList: [ExerciseItem] { all.filter { inSection($0, section) } }
    private var shown: [ExerciseItem] {
        let base = sectionList.filter { section != "train" || muscle == "ALL" || $0.muscleGroupPrimary == muscle }
            .filter { section != "train" || gear.isEmpty || ($0.equipment ?? []).contains(gear) }
        return ExerciseSearch.filter(base, query: query) { (name: $0.nameRu, alt: $0.altNames, desc: $0.descriptionRu) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12, pinnedViews: []) {
                    TabHeader(title: tr("Упражнения"), sub: tf("%@ упражнений", sectionList.count), subID: "ex-count", size: 30) {
                        Button { adding = true } label: {
                            Label(tr("Своё"), systemImage: "plus").font(.system(size: 14, weight: .heavy)).padding(.horizontal, 16).frame(minHeight: 44)
                                .background(T.accent, in: Capsule()).foregroundStyle(T.onAccent)
                        }.buttonStyle(.plain).accessibilityIdentifier("ex-add")
                    }
                    Button { complexes = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "play.fill").foregroundStyle(T.onAccent).frame(width: 40, height: 40).background(T.accent, in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("Комплексы упражнений")).font(.system(size: 15, weight: .heavy))
                                Text(tr("Ролики, где показан целый комплекс")).font(.system(size: 12)).foregroundStyle(T.textSecondary)
                            }
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(T.textSecondary)
                        }.padding(.horizontal, 14).padding(.vertical, 12).designCard()
                    }.buttonStyle(.plain).accessibilityIdentifier("ex-complexes")

                    sections
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(T.textSecondary)
                        TextField(tr("Найти упражнение…"), text: $query).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("ex-search")
                        if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(tr("Очистить")) }
                    }.padding(.leading, 14).padding(.trailing, query.isEmpty ? 14 : 2).frame(minHeight: 48).designCard(radius: 14)
                    if section == "train" { muscleChips; gearChips }
                    viewSwitch

                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("ex-error") }
                    if !loaded && error.isEmpty { ProgressView().padding(30) }
                    if pictures { pictureGrid } else { ForEach(shown) { ex in card(ex) } }
                    if loaded && shown.isEmpty { Text(tr("Упражнений не найдено")).foregroundStyle(T.textSecondary).padding(30).accessibilityIdentifier("ex-empty") }
                }.padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(T.bg.ignoresSafeArea()).navigationBarHidden(true)
            .sheet(item: $opened) { e in
                NavigationStack {
                    ScrollView { ExerciseBody(ex: e).padding(16) }.background(T.bg).navigationTitle(e.nameRu).navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Готово")) { opened = nil }.accessibilityIdentifier("ex-picture-done") } }
                }
            }
            .sheet(isPresented: $adding) { NewExerciseView { Task { await load() } } }
            .sheet(isPresented: $complexes) { NavigationStack { ComplexesView().toolbar { ToolbarItem(placement: .topBarTrailing) { Button(tr("Закрыть")) { complexes = false } } } } }
        }.task { await load() }
    }

    private func load() async {
        do {
            async let list = API.shared.exerciseCatalog()
            async let ids = API.shared.favoriteIDs("exercises")
            all = try await list; favs = Set(try await ids); error = ""
        } catch { self.error = loadText(error) }
        loaded = true
        if gearNames.isEmpty, let o = try? await API.shared.filterOptions() { gearNames = Dictionary(o.places.flatMap(\.items).map { ($0.slug, $0.nameRu) }, uniquingKeysWith: { a, _ in a }) }
    }

    /// Разделы практик — только те, в которых есть упражнения.
    private var sections: some View {
        let list = [("train", tr("Упражнения"))] + ExLabels.practices.filter { k, _ in all.contains { inSection($0, k) } }
        return SegBar(options: list, selected: section, idPrefix: "ex-section") { section = $0; muscle = "ALL"; gear = ""; expanded = nil }
    }

    private var muscleChips: some View {
        FlowLayout(spacing: 8) {
            ForEach([("ALL", tr("Все"))] + ExLabels.muscles, id: \.0) { k, l in
                let on = muscle == k
                Button { muscle = k } label: {
                    Text(l).font(.system(size: 13, weight: on ? .heavy : .semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                        .background(on ? T.accent : T.surface, in: Capsule()).overlay(Capsule().stroke(on ? T.accent : T.border, lineWidth: 1.5))
                        .foregroundStyle(on ? T.onAccent : T.text)
                }.buttonStyle(.plain).accessibilityIdentifier("ex-mg-\(k)").accessibilityAddTraits(on ? .isSelected : [])
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// По снаряду (владелец, 31.12.2026): турник, брусья и пол первыми, остальные по числу упражнений.
    @ViewBuilder private var gearChips: some View {
        let count = Dictionary(sectionList.flatMap { $0.equipment ?? [] }.map { ($0, 1) }, uniquingKeysWith: +)
        let first = ["high_bar", "parallel_bars", "floor"]
        let slugs = first.filter { count[$0] != nil } + count.keys.filter { !first.contains($0) }.sorted { (count[$0]!, $1) > (count[$1]!, $0) }
        if !slugs.isEmpty, !gearNames.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([""] + slugs.filter { gearNames[$0] != nil }, id: \.self) { s in
                        let on = gear == s
                        Button { gear = s } label: {
                            Text(s.isEmpty ? tr("Любой снаряд") : gearNames[s] ?? s).font(.system(size: 13, weight: on ? .heavy : .semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                                .background(on ? T.accent : T.surface, in: Capsule()).overlay(Capsule().stroke(on ? T.accent : T.border, lineWidth: 1.5))
                                .foregroundStyle(on ? T.onAccent : T.text)
                        }.buttonStyle(.plain).accessibilityIdentifier("ex-gear-\(s.isEmpty ? "all" : s)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var viewSwitch: some View {
        SegBar(options: [(false, tr("Списком")), (true, tr("Картинками"))], selected: pictures, idPrefix: "ex-view") { pictures = $0; expanded = nil }
    }

    /// Поиск глазами: сначала упражнения с картинкой.
    private var pictureGrid: some View {
        let list = shown.filter { !$0.imageUrls.isEmpty } + shown.filter(\.imageUrls.isEmpty)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3), spacing: 14) {
            ForEach(list) { e in
                Button { opened = e } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            T.surface2
                            Image(systemName: "dumbbell").font(.system(size: 24, weight: .semibold)).foregroundStyle(T.textSecondary)
                            if let u = e.imageUrls.first.flatMap({ API.shared.mediaURL($0) }) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                        }.aspectRatio(0.8, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12))
                        Text(e.nameRu).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.text).multilineTextAlignment(.center).lineLimit(3)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("ex-picture-\(e.id)")
            }
        }
    }

    private func card(_ ex: ExerciseItem) -> some View {
        let open = expanded == ex.id
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Group {
                    if let u = ex.imageUrls.first.flatMap({ API.shared.mediaURL($0) }) {
                        AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    } else { Image(systemName: "dumbbell").font(.system(size: 22, weight: .semibold)).foregroundStyle(T.textSecondary) }
                }.frame(width: 56, height: 56).background(T.surface2).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(ex.nameRu).font(.system(size: 16, weight: .bold)).multilineTextAlignment(.leading)
                        if ex.ownerUserId != nil { Text(tr("МОЁ")).font(.system(size: 10, weight: .bold)).foregroundStyle(T.accentText).padding(.horizontal, 6).padding(.vertical, 2).background(T.accent.opacity(0.15), in: Capsule()) }
                    }
                    if let a = ExerciseSearch.matchedAlias(query, name: ex.nameRu, aliases: ex.aliases) { Text(a).font(.system(size: 13)).foregroundStyle(T.textSecondary) }
                    HStack(spacing: 8) {
                        Text(ExLabels.muscle(ex.muscleGroupPrimary)).font(.system(size: 13)).foregroundStyle(T.textSecondary)
                        HStack(spacing: 3) { ForEach(1...5, id: \.self) { d in Circle().fill(d <= ex.difficulty ? T.accent : T.border).frame(width: 6, height: 6) } }
                    }
                }
                Spacer(minLength: 4)
                Button { Task { await toggleFav(ex.id) } } label: {
                    Image(systemName: favs.contains(ex.id) ? "heart.fill" : "heart").font(.system(size: 19)).foregroundStyle(favs.contains(ex.id) ? T.heart : T.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(favs.contains(ex.id) ? tr("Убрать из избранного") : tr("В избранное")).accessibilityIdentifier("fav-\(ex.id)")
                Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 180 : 0)).foregroundStyle(T.textSecondary)
            }
            .padding(12).contentShape(Rectangle()).onTapGesture { withAnimation(.easeOut(duration: 0.2)) { expanded = open ? nil : ex.id } }
            .accessibilityElement(children: .contain)
            if open { ExerciseBody(ex: ex).padding(.horizontal, 12).padding(.bottom, 14) }
        }
        .designCard()
    }

    private func toggleFav(_ id: String) async {
        let was = favs.contains(id)
        if was { favs.remove(id) } else { favs.insert(id) }
        do { let on = try await API.shared.toggleFavorite("exercises", id: id); if on { favs.insert(id) } else { favs.remove(id) } }
        catch { if was { favs.insert(id) } else { favs.remove(id) }; self.error = errorText(error) }
    }
}

/// Раскрытая карточка: кадры движения, мышцы, описание, совет, по умолчанию, оборудование, тренировки с этим упражнением.
struct ExerciseBody: View {
    let ex: ExerciseItem
    @State private var info: ExerciseInfo?
    @State private var workouts: [WorkoutRef]?
    @State private var failed = false
    @State private var frame = 0
    private let timer = Timer.publish(every: 1.1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !ex.imageUrls.isEmpty {
                let u = ex.imageUrls[frame % ex.imageUrls.count]
                AsyncImage(url: API.shared.mediaURL(u)) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                    .frame(maxWidth: 280).aspectRatio(3.0 / 4.0, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(T.border, lineWidth: 1)).frame(maxWidth: .infinity)
                    .onReceive(timer) { _ in if ex.imageUrls.count > 1 { frame += 1 } }
            }
            MuscleMap(groups: [ex.muscleGroupPrimary] + ex.muscleGroupsSecondary, height: 150, color: ExLabels.colors[ex.muscleGroupPrimary] ?? T.accent)
                .padding(10).background(T.surface, in: RoundedRectangle(cornerRadius: 12))
            FlowLayout(spacing: 6) {
                Text(ExLabels.muscle(ex.muscleGroupPrimary)).font(.system(size: 12, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 4)
                    .background(ExLabels.colors[ex.muscleGroupPrimary] ?? T.accent, in: Capsule())
                ForEach(ex.muscleGroupsSecondary, id: \.self) { m in
                    Text(ExLabels.muscle(m)).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.textSecondary).padding(.horizontal, 10).padding(.vertical, 4)
                        .overlay(Capsule().stroke(T.border, lineWidth: 1))
                }
            }
            if let v = info?.videoUrl, let u = URL(string: v) {
                SwiftUI.Link(destination: u) { Label(tr("Смотреть ролик"), systemImage: "play.circle.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(T.accentText) }
            }
            if let a = ex.aliases, !a.isEmpty { Text(tf("Ещё называют: %@", a.replacingOccurrences(of: ";", with: ","))).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.textSecondary).accessibilityIdentifier("ex-aliases") }
            Text(ex.descriptionRu).font(.system(size: 14)).foregroundStyle(T.textSecondary).accessibilityIdentifier("ex-description")
            if let tips = info?.tipsRu, !tips.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label(tr("СОВЕТ ТРЕНЕРА"), systemImage: "lightbulb").font(.system(size: 11, weight: .bold)).foregroundStyle(T.accentText)
                    Text(tips).font(.system(size: 14)).foregroundStyle(T.textSecondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(T.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10)).accessibilityIdentifier("ex-tips")
            }
            HStack(spacing: 10) {
                stat(tr("По умолчанию"), ex.exerciseType == "REPS" ? tf("%@ повт.", ex.defaultReps ?? 0) : tf("%@ сек", ex.defaultDurationSec ?? 0))
                if let eq = info?.equipment, !eq.isEmpty { stat(tr("Оборудование"), eq.map(\.nameRu).joined(separator: ", ")) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("ТРЕНИРОВКИ С ЭТИМ УПРАЖНЕНИЕМ") + (workouts.map { " · \($0.count)" } ?? "")).font(.system(size: 11, weight: .heavy)).foregroundStyle(T.textSecondary)
                if failed { Text(tr("Не загрузилось — проверь связь")).font(.footnote).foregroundStyle(T.textSecondary) }
                else if let w = workouts {
                    if w.isEmpty { Text(tr("В каталоге пока нет тренировок с этим упражнением")).font(.footnote).foregroundStyle(T.textSecondary) }
                    ForEach(w) { r in
                        HStack { Text(r.name).lineLimit(1); Spacer(minLength: 8)
                            Text((ExLabels.formats[r.format] ?? "") + (r.minutes > 0 ? tf(" · %@ мин", r.minutes) : "")).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.textSecondary) }
                            .font(.system(size: 14, weight: .semibold)).padding(.vertical, 8).overlay(alignment: .top) { Rectangle().fill(T.border).frame(height: 1) }
                    }
                } else { Text(tr("Загружаю…")).font(.footnote).foregroundStyle(T.textSecondary) }
            }.accessibilityIdentifier("ex-workouts")
        }
        .task {
            async let i = try? API.shared.exerciseInfo(ex.id)
            do { workouts = try await API.shared.exerciseWorkouts(ex.id) } catch { failed = true }
            info = await i
        }
    }

    private func stat(_ l: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(l).font(.system(size: 11)).foregroundStyle(T.textSecondary)
            Text(v).font(.system(size: 14, weight: .bold))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(T.text.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Своё упражнение

struct NewExerciseView: View {
    var onCreated: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var askCancel = false
    private var changed: Bool { ![name, nameEn, desc, tips].allSatisfy(\.isEmpty) }
    init(name: String = "", onCreated: @escaping () -> Void) { self.onCreated = onCreated; _name = State(initialValue: name) }
    @State private var nameEn = ""
    @State private var category = "STRENGTH"
    @State private var primary = "FULL_BODY"
    @State private var secondary: [String] = []
    @State private var type = "REPS"
    @State private var difficulty = 3
    @State private var reps = "10"
    @State private var seconds = "30"
    @State private var desc = ""
    @State private var tips = ""
    @State private var error = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Название")) {
                    TextField(tr("Название"), text: $name).accessibilityIdentifier("new-ex-name")
                    TextField(tr("Название по-английски (необязательно)"), text: $nameEn)
                }
                Section(tr("Категория")) { FlowChips(options: [("STRENGTH", tr("Силовое")), ("CARDIO", tr("Кардио")), ("FLEXIBILITY", tr("Гибкость")), ("BALANCE", tr("Баланс")), ("WARMUP", tr("Разминка")), ("COOLDOWN", tr("Заминка"))], isOn: { category == $0 }, tap: { category = $0 }, idPrefix: "new-cat-") }
                Section(tr("Основная группа мышц")) { FlowChips(options: ExLabels.muscles, isOn: { primary == $0 }, tap: { primary = $0; secondary.removeAll { $0 == primary } }, idPrefix: "new-mg-") }
                Section(tr("Дополнительные группы")) {
                    FlowChips(options: ExLabels.muscles.filter { $0.0 != primary }, isOn: { secondary.contains($0) }, tap: { g in if let i = secondary.firstIndex(of: g) { secondary.remove(at: i) } else { secondary.append(g) } }, idPrefix: "new-mg2-")
                }
                Section(tr("Тип")) {
                    Chips(options: [("REPS", tr("Повторения")), ("TIME", tr("Время"))], isOn: { type == $0 }, tap: { type = $0 }, idPrefix: "new-type-")
                    if type == "REPS" { TextField(tr("Повторений по умолчанию"), text: $reps).keyboardType(.numberPad) } else { TextField(tr("Секунд по умолчанию"), text: $seconds).keyboardType(.numberPad) }
                }
                Section(tr("Сложность")) { Stepper(tf("%@ из 5", difficulty), value: $difficulty, in: 1...5) }
                Section(tr("Описание")) { TextField(tr("Как выполнять"), text: $desc, axis: .vertical).lineLimit(3...8) }
                Section(tr("Совет")) { TextField(tr("Совет тренера (необязательно)"), text: $tips, axis: .vertical).lineLimit(2...5) }
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("new-ex-error") }
            }
            .scrollContentBackground(.hidden).background(T.bg)
            .navigationTitle(tr("Своё упражнение")).navigationBarTitleDisplayMode(.inline)
            .unsavedGuard(changed, ask: $askCancel) { dismiss() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Отмена")) { if changed { askCancel = true } else { dismiss() } }.accessibilityIdentifier("new-ex-cancel") }
                ToolbarItem(placement: .confirmationAction) { Button(saving ? tr("Сохранение…") : tr("Создать")) { Task { await save() } }.disabled(saving).accessibilityIdentifier("new-ex-save") }
            }
        }
    }

    private func save() async {
        var f: [String: Any] = ["nameRu": name, "nameEn": nameEn, "category": category, "muscleGroupPrimary": primary, "muscleGroupsSecondary": secondary,
                                "difficulty": difficulty, "exerciseType": type, "descriptionRu": desc, "tipsRu": tips]
        if type == "REPS" { f["defaultReps"] = Int(reps) ?? 10 } else { f["defaultDurationSec"] = Int(seconds) ?? 30 }
        let body = profilePatch(f)
        saving = true; error = ""
        do { try await API.shared.createExercise(body); onCreated(); dismiss() } catch { self.error = errorText(error) }
        saving = false
    }
}
