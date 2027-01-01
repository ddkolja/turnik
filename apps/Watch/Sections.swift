import SwiftUI
import TurnikEngine
import Charts

/// Разделы часов — те же, что на телефоне: Тренировки, Упражнения, Дневник, Лента, Прогресс, Профиль —
/// и отдельно «Шаги»: это не тренировка.
/// Корень — список разделов: на часах это надёжнее страниц, которые на устройстве сливались в один экран.
/// В отладочной сборке первый раздел задаётся ключом `-section N` (0…6) — так тесты открывают нужный экран.
struct WatchHome: View {
    @ObservedObject var m: Model
    @State private var section = WatchHome.initialSectionValue
    static var initialSection: Int {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "-section"), i + 1 < a.count, let n = Int(a[i + 1]), (0...6).contains(n) { return n }
        #endif
        return 0
    }
    static var initialSectionValue: WatchSection { WatchSection(rawValue: initialSection) ?? .library }
    var body: some View {
        // Разделы как на телефоне: один раздел — один экран, переключение свайпом (страницы, а не меню).
        TabView(selection: $section) {
            NavigationStack { WatchLibrary(m: m) }.tag(WatchSection.library)
            NavigationStack { WatchExercises() }.tag(WatchSection.exercises)
            NavigationStack { WatchDiary() }.tag(WatchSection.diary)
            NavigationStack { WatchFeed() }.tag(WatchSection.feed)
            NavigationStack { WatchProgress() }.tag(WatchSection.progress)
            NavigationStack { WatchSteps() }.tag(WatchSection.steps)
            NavigationStack { WatchProfile() }.tag(WatchSection.profile)
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
    }
}

enum WatchSection: Int, CaseIterable, Identifiable, Hashable {
    case library = 0, exercises, diary, feed, progress, profile, steps
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .library: tr("Тренировки")
        case .exercises: tr("Упражнения")
        case .diary: tr("Дневник")
        case .feed: tr("Лента")
        case .progress: tr("Прогресс")
        case .profile: tr("Профиль")
        case .steps: tr("Шаги")
        }
    }
    var icon: String {
        switch self {
        case .library: "figure.strengthtraining.traditional"
        case .exercises: "list.bullet"
        case .diary: "book"
        case .feed: "person.2"
        case .progress: "chart.line.uptrend.xyaxis"
        case .profile: "person.crop.circle"
        case .steps: "figure.walk"
        }
    }
}

private enum WatchAPI {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let v = f.date(from: s) { return v }
            f.formatOptions = [.withInternetDateTime]
            if let v = f.date(from: s) { return v }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: s))
        }
        return d
    }()
    static func get<T: Decodable>(_ path: String, as: T.Type) async throws -> T { try decoder.decode(T.self, from: try await Net.call("GET", path)) }
    static func minutes(_ sec: Int) -> String { "\(max(1, Int((Double(sec) / 60).rounded()))) \(tr("мин"))" }
}

/// Заглавие раздела со статусом загрузки: общая обвязка для списков.
private struct Loading: View {
    let loaded: Bool, empty: Bool, error: String, emptyText: String
    var body: some View {
        if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
        else if !loaded { ProgressView().frame(maxWidth: .infinity) }
        else if empty { Text(emptyText).font(.footnote).foregroundStyle(T.dim) }
    }
}

// MARK: Упражнения

private struct WExercise: Decodable, Identifiable, Hashable {
    let id: String, nameRu: String, nameEn: String
    let muscleGroupPrimary: String, descriptionRu: String
    let difficulty: Int
    let aliases: String?
}

private func muscleName(_ k: String) -> String {
    ["CHEST": tr("Грудь"), "BACK": tr("Спина"), "SHOULDERS": tr("Плечи"), "ARMS": tr("Руки"), "CORE": tr("Пресс"), "LEGS": tr("Ноги"), "FULL_BODY": tr("Всё тело"), "CARDIO_GROUP": tr("Кардио")][k] ?? k
}

struct WatchExercises: View {
    @State private var all: [WExercise] = []
    @State private var query = ""
    @State private var loaded = false
    @State private var error = ""
    private var rows: [WExercise] {
        Array(ExerciseSearch.filter(all, query: query) { (name: $0.nameRu, alt: [$0.nameEn, $0.aliases].compactMap { $0 }.joined(separator: " "), desc: muscleName($0.muscleGroupPrimary)) }.prefix(80))
    }
    var body: some View {
        List {
            Loading(loaded: loaded, empty: rows.isEmpty, error: error, emptyText: tr("Ничего не найдено"))
            ForEach(rows) { e in
                NavigationLink { WatchExerciseCard(e: e) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppLang.code == "en" ? e.nameEn : e.nameRu).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                        if let a = ExerciseSearch.matchedAlias(query, name: e.nameRu, aliases: e.aliases) { Text(a).font(.caption2).foregroundStyle(T.dim) }
                        Text("\(muscleName(e.muscleGroupPrimary)) · \(e.difficulty) ★").font(.caption2).foregroundStyle(T.dim)
                    }
                }
            }
        }
        .searchable(text: $query)
        .navigationTitle(tr("Упражнения"))
        .task { do { all = try await WatchAPI.get("v1/exercises", as: [WExercise].self); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
}

private struct WatchExerciseCard: View {
    let e: WExercise
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(muscleName(e.muscleGroupPrimary)) · \(e.difficulty) ★").font(.caption).foregroundStyle(T.accent)
                if !e.descriptionRu.isEmpty { Text(e.descriptionRu).font(.footnote) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.navigationTitle(AppLang.code == "en" ? e.nameEn : e.nameRu)
    }
}

// MARK: Дневник

private struct WSessionExercise: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let sets: Int
    let reps: [Int]
    let skipped: Bool
}

private struct WSession: Decodable, Identifiable, Hashable {
    let id: String
    let workoutName: String?
    let startedAt: Date
    let durationSec: Int
    let kcal: Int?
    let hrAvg: Int?
    let exercises: [WSessionExercise]
}

struct WatchDiary: View {
    @State private var rows: [WSession] = []
    @State private var loaded = false
    @State private var error = ""
    var body: some View {
        List {
            Loading(loaded: loaded, empty: rows.isEmpty, error: error, emptyText: tr("Пока нет законченных тренировок"))
            ForEach(rows) { r in
                NavigationLink { WatchSessionCard(r: r) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.workoutName ?? tr("Тренировка")).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                        Text(r.startedAt.formatted(.dateTime.day().month().hour().minute().locale(AppLang.locale))).font(.caption2).foregroundStyle(T.dim)
                        HStack(spacing: 8) {
                            Text(WatchAPI.minutes(r.durationSec))
                            if let k = r.kcal, k > 0 { Text("\(k) \(tr("ккал"))") }
                            if let h = r.hrAvg, h > 0 { Label("\(h)", systemImage: "heart.fill").foregroundStyle(T.heart) }
                        }.font(.caption2)
                    }
                }
            }
        }
        .navigationTitle(tr("Дневник"))
        .task { await reload() }
        .refreshable { await reload() }
    }
    private func reload() async {
        do { rows = try await WatchAPI.get("v1/history?limit=50", as: [WSession].self); error = "" } catch { self.error = error.localizedDescription }
        loaded = true
    }
}

/// Что было в тренировке: упражнения с подходами и повторами, пропущенные — серым.
private struct WatchSessionCard: View {
    let r: WSession
    private var done: [WSessionExercise] { r.exercises.filter { !$0.skipped } }
    private var skipped: Int { r.exercises.count - done.count }
    var body: some View {
        List {
            HStack(spacing: 4) {
                Metric(value: "\(max(1, r.durationSec / 60))", label: tr("мин"), size: 19)
                Metric(value: r.kcal.map { "\($0)" } ?? "—", label: tr("ккал"), color: T.time, size: 19)
                Metric(value: r.hrAvg.map { "\($0)" } ?? "—", label: tr("пульс"), color: T.heart, size: 19)
            }.listRowBackground(Color.clear)
            if skipped > 0 {
                Text(tf("%@ пропущено", skipped)).font(.caption2).foregroundStyle(T.dim).listRowBackground(Color.clear)
            }
            ForEach(r.exercises) { x in
                HStack(spacing: 6) {
                    Text(x.name).font(.system(size: 12)).lineLimit(2).foregroundStyle(x.skipped ? T.faint : .white)
                    Spacer(minLength: 4)
                    Text(x.skipped ? tr("пропущено") : setLine(x)).font(.system(size: 12, weight: .bold)).monospacedDigit()
                        .foregroundStyle(x.skipped ? T.faint : T.accent)
                }
            }
        }
        .navigationTitle(r.workoutName ?? tr("Тренировка"))
    }
    /// «3×10» — подходы на повторы; если подходов нет, показываем повторы как есть.
    private func setLine(_ x: WSessionExercise) -> String {
        let done = x.reps.filter { $0 > 0 }   // ноль — в этом круге упражнение не делали
        guard !done.isEmpty else { return "—" }
        let r = done.map(String.init).joined(separator: "·")
        return done.count > 1 ? "\(done.count)×\(r)" : r
    }
}

// MARK: Лента

private struct WPost: Decodable, Identifiable, Hashable {
    struct Author: Decodable, Hashable { let name: String }
    let id: String, createdAt: Date
    let content: String?
    var likesCount: Int
    let commentsCount: Int
    var likedByMe: Bool
    let author: Author
}
private struct WPosts: Decodable { let posts: [WPost] }

struct WatchFeed: View {
    @State private var tab = "all"
    @State private var draft = ""
    @State private var rows: [WPost] = []
    @State private var loaded = false
    @State private var error = ""
    var body: some View {
        List {
            Picker(tr("Лента"), selection: $tab) { Text(tr("Все")).tag("all"); Text(tr("Друзья")).tag("friends") }
            TextField(tr("Новая запись"), text: $draft).submitLabel(.send).onSubmit { Task { await publish() } }
            Loading(loaded: loaded, empty: rows.isEmpty, error: error, emptyText: tr("Пока пусто"))
            ForEach($rows) { $p in
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.author.name).font(.caption.weight(.bold)).foregroundStyle(T.accent)
                    if let c = p.content, !c.isEmpty { Text(c).font(.footnote).lineLimit(6) }
                    HStack {
                        Button { Task { await like(&p) } } label: { Label("\(p.likesCount)", systemImage: p.likedByMe ? "heart.fill" : "heart") }
                            .buttonStyle(.borderless).foregroundStyle(p.likedByMe ? T.heart : T.dim)
                        Label("\(p.commentsCount)", systemImage: "bubble.left").foregroundStyle(T.dim)
                    }.font(.caption2)
                }
            }
        }
        .navigationTitle(tr("Лента"))
        .task(id: tab) { await reload() }
    }

    private func reload() async {
        loaded = false
        do { rows = try await WatchAPI.get("v1/posts?tab=\(tab)", as: WPosts.self).posts; error = "" } catch { self.error = error.localizedDescription }
        loaded = true
    }
    private func like(_ p: inout WPost) async {
        struct R: Decodable { let liked: Bool, likesCount: Int }
        guard let d = try? await Net.call("POST", "v1/posts/\(p.id)/like"), let r = try? JSONDecoder().decode(R.self, from: d) else { return }
        p.likedByMe = r.liked; p.likesCount = r.likesCount
    }
    private func publish() async {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
        let b: [String: Any] = ["content": t, "videoUrl": "", "visibility": tab == "friends" ? "FRIENDS" : "PUBLIC", "media": []]
        do { _ = try await Net.call("POST", "v1/posts", body: try JSONSerialization.data(withJSONObject: b)); draft = ""; await reload() }
        catch { self.error = errorText(error) }
    }
}

// MARK: Прогресс

/// Ответ /v1/progress: всё, что показывал старый экран прогресса на часах — кольцо недели, календарь,
/// цифры, уровень и вес. Раньше здесь были только цифры и столбики недели.
private struct WProgress: Decodable {
    struct Streak: Decodable { let current: Int, best: Int }
    struct Level: Decodable { let level: Int, xpInLevel: Int, xpForNext: Int }
    struct Weight: Decodable {
        struct Entry: Decodable { let kg: Double, date: String }
        let entries: [Entry]
        let targetKg: Double?
        let delta: Double?
    }
    let workouts: Int, hours: String, kcal: Int, todayFill: Double
    let heatmap: [[Int]]
    let streak: Streak
    let level: Level
    let weight: Weight
}

struct WatchProgress: View {
    @State private var p: WProgress?
    @State private var goal = 3
    @State private var error = ""
    var body: some View {
        List {
            if let p {
                ring(p).listRowBackground(Color.clear)
                calendar(p).listRowBackground(Color.clear)
                row(tr("Тренировок"), "\(p.workouts)")
                row(tr("Дней в серии"), "\(p.streak.current)")
                row(tr("Время"), "\(p.hours) \(tr("ч"))")
                row(tr("Ккал"), "\(p.kcal)")
                row(tr("Уровень"), "\(p.level.level) · \(p.level.xpInLevel)/\(p.level.xpForNext) XP")
                if let w = p.weight.entries.first {
                    HStack {
                        Text(tr("Вес")).foregroundStyle(T.dim)
                        Spacer()
                        Text(String(format: "%.1f %@", w.kg, tr("кг"))).fontWeight(.bold).monospacedDigit()
                        if let d = p.weight.delta, d != 0 {
                            Text(String(format: "%@%.1f", d > 0 ? "+" : "", d))
                                .fontWeight(.bold).monospacedDigit().foregroundStyle(d > 0 ? T.warn : T.good)
                        }
                    }.font(.footnote)
                }
            } else if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
            else { ProgressView().frame(maxWidth: .infinity) }
        }
        .navigationTitle(tr("Прогресс"))
        .task {
            let tz = TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            do {
                p = try await WatchAPI.get("v1/progress?tz=\(tz)", as: WProgress.self)
                if let me = try? await WatchAPI.get("v1/me", as: WMe.self) { goal = max(1, me.weeklyGoal) }
            } catch { self.error = error.localizedDescription }
        }
    }

    /// Буквы дней недели с понедельника на языке приложения.
    private var weekLetters: [String] {
        var cal = Calendar.current
        cal.locale = AppLang.locale
        let s = cal.veryShortWeekdaySymbols
        return (0..<7).map { s[($0 + 1) % 7] }
    }

    /// Кольцо недели: сколько дней из цели закрыто за последние семь дней — как в старом приложении.
    private func ring(_ p: WProgress) -> some View {
        let week = p.heatmap.last ?? []
        let days = week.filter { $0 > 0 }.count
        let frac = min(1, Double(days) / Double(max(goal, 1)))
        let closed = days >= goal
        return HStack(spacing: 10) {
            ZStack {
                Circle().stroke(T.track, lineWidth: 7)
                Circle().trim(from: 0, to: frac)
                    .stroke(closed ? T.good : T.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(days)").font(.system(size: 17, weight: .heavy)).monospacedDigit()
            }.frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("НЕДЕЛЯ")).font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(T.faint)
                Text(closed ? tr("Цель закрыта") : tf("ещё %@ из %@", goal - days, goal))
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(closed ? T.good : .white).lineLimit(2)
                Text(tf("%@ из %@ дней с тренировкой", days, 7)).font(.system(size: 9)).foregroundStyle(T.faint)
            }
            Spacer(minLength: 0)
        }.card()
    }

    /// Календарь пяти недель: столбец — день недели с понедельника, ярче — больше минут.
    private func calendar(_ p: WProgress) -> some View {
        let rows = Array(p.heatmap.suffix(5))
        let names = weekLetters
        let todayCol = (Calendar.current.component(.weekday, from: Date()) + 6) % 7
        let todayRow = rows.count - 1
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { i in
                    Text(names[i]).font(.system(size: 8, weight: i >= 5 ? .bold : .regular))
                        .foregroundStyle(i >= 5 ? T.dim : T.faint).frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<rows.count, id: \.self) { w in
                HStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { d in
                        let min = w < rows.count && d < rows[w].count ? rows[w][d] : 0
                        RoundedRectangle(cornerRadius: 3)
                            .fill(min == 0 ? T.track : T.accent.opacity(min >= 3 ? 1 : min >= 2 ? 0.7 : 0.45))
                            .frame(height: 13)
                            .overlay(w == todayRow && d == todayCol
                                     ? RoundedRectangle(cornerRadius: 3).stroke(.white, lineWidth: 1.2) : nil)
                    }
                }
            }
            Text(tr("Закрашен день — была тренировка")).font(.system(size: 8)).foregroundStyle(T.faint)
        }.card()
    }

    private func row(_ t: String, _ v: String) -> some View {
        HStack { Text(t).foregroundStyle(T.dim); Spacer(); Text(v).fontWeight(.bold).monospacedDigit() }.font(.footnote)
    }
}

// MARK: Профиль

/// Короткий профиль для часов: имя, цифры, язык, цель недели.
private struct WProfile: Decodable {
    let displayName: String
    let email: String?
    let workouts: Int?
    let currentStreak: Int?
    let xp: Int
    let level: Int
    var locale: String
    var weeklyGoal: Int?
}

/// Минимум из /v1/me, который нужен разделу «Прогресс»: цель недели.
private struct WMe: Decodable { let weeklyGoal: Int }

struct WatchProfile: View {
    @State private var p: WProfile?
    @State private var error = ""
    @AppStorage("watchArt") private var art = true
    var body: some View {
        List {
            if let p {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.displayName).font(.headline)
                    if let e = p.email, !e.isEmpty { Text(e).font(.caption2).foregroundStyle(T.dim) }
                }
                if let w = p.workouts { HStack { Text(tr("Тренировок")).foregroundStyle(T.dim); Spacer(); Text("\(w)").fontWeight(.bold) }.font(.footnote) }
                if let s = p.currentStreak { HStack { Text(tr("Дней в серии")).foregroundStyle(T.dim); Spacer(); Text("\(s)").fontWeight(.bold) }.font(.footnote) }
                HStack { Text(tr("Уровень")).foregroundStyle(T.dim); Spacer(); Text("\(p.level) · \(p.xp) XP").fontWeight(.bold).monospacedDigit() }.font(.footnote)
                Picker(tr("Язык"), selection: Binding(get: { p.locale }, set: { v in self.p?.locale = v; Task { await patch(["locale": v]); AppLang.code = v } })) {
                    Text("Русский").tag("ru"); Text("English").tag("en")
                }
                Stepper(value: Binding(get: { p.weeklyGoal ?? 3 }, set: { v in self.p?.weeklyGoal = v; Task { await patch(["weeklyGoal": v]) } }), in: 1...7) {
                    Text("\(tr("В неделю")): \(p.weeklyGoal ?? 3)").font(.footnote)
                }
                NavigationLink { WatchSound() } label: {
                    HStack { Text(tr("Звук")); Spacer(); Text(watchSoundSummary).font(.caption2).foregroundStyle(T.dim) }
                }
                NavigationLink(tr("Тишина на тренировке")) { WatchQuiet() }
                Toggle(tr("Картинки техники"), isOn: $art).tint(T.accent).accessibilityIdentifier("watch-art")
                Text(tr("Остальные настройки профиля — на телефоне")).font(.caption2).foregroundStyle(T.dim)
            } else if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
            else { ProgressView().frame(maxWidth: .infinity) }
        }
        .navigationTitle(tr("Профиль"))
        .task { do { p = try await WatchAPI.get("v1/me", as: WProfile.self) } catch { self.error = error.localizedDescription } }
    }
    private func patch(_ f: [String: Any]) async {
        do { _ = try await Net.call("PATCH", "v1/me", body: try JSONSerialization.data(withJSONObject: f)) } catch { self.error = errorText(error) }
    }
}

// MARK: Звук на часах

/// Подпись в профиле: включены ли сигналы.
var watchSoundSummary: String {
    let d = UserDefaults.standard
    let on = (d.object(forKey: "soundOn") as? Bool ?? true) && (d.object(forKey: "signalsOn") as? Bool ?? true)
    return on ? tr("сигналы") : tr("выкл")
}

/// Звуки тренировки на часах: голоса здесь нет — только бипы отсчёта, их можно выключить.
/// Ключи те же, что у экрана «Звук» на телефоне.
/// На часах приложению нечем включить «Не беспокоить» — показываем, как это сделать за два касания.
struct WatchQuiet: View {
    var body: some View {
        List {
            Text(tr("Перед тренировкой: боковая кнопка → «Фокусирование» → «Не беспокоить». Замолчат и часы, и iPhone.")).font(.footnote)
            Text(tr("Или включите это на iPhone: Turnik → Профиль → «Тишина на тренировке» — тогда включается само.")).font(.footnote)
            Text(tr("Само приложение на часах заглушить уведомления не может.")).font(.caption2).foregroundStyle(T.dim)
        }.navigationTitle(tr("Тишина"))
    }
}

struct WatchSound: View {
    @AppStorage("soundOn") private var sound = true
    @AppStorage("signalsOn") private var signals = true
    @AppStorage("hapticsOn") private var haptics = true
    @AppStorage("signalVol") private var vol = 1.0
    @AppStorage("voiceVol") private var voiceVol = 1.0
    @AppStorage(WorkoutPrefs.voiceOnWatch) private var voice = false
    @State private var status = ""
    var body: some View {
        List {
            Toggle(tr("Звук в тренировке"), isOn: $sound).tint(T.accent)
            PrefToggle(title: tr("Голос на часах"), key: WorkoutPrefs.voiceOnWatch, id: "snd-voice-watch").disabled(!sound)
            if voice {
                HStack(spacing: 6) {
                    Image(systemName: "waveform").font(.system(size: 10)).foregroundStyle(T.dim)
                    Slider(value: $voiceVol, in: 0.1...1).tint(T.accent).disabled(!sound).accessibilityIdentifier("snd-voice-vol")
                }
                Button { WatchCues.shared.previewVoice() } label: { Label(tr("Проверить голос"), systemImage: "play.circle") }
                    .disabled(!sound).accessibilityIdentifier("snd-voice-test")
            }
            Toggle(tr("Сигналы отсчёта"), isOn: $signals).tint(T.accent).disabled(!sound)
            Toggle(tr("Вибрация"), isOn: $haptics).tint(T.accent)
            HStack(spacing: 6) {
                Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(T.dim)
                Slider(value: $vol, in: 0.1...1).tint(T.accent).disabled(!sound || !signals)
            }
            Button { status = WatchCues.shared.playPreview() } label: {
                Label(tr("Проверить сигнал"), systemImage: "play.circle")
            }.disabled(!sound && !haptics).accessibilityIdentifier("snd-test")
            if !status.isEmpty { Text(status).font(.system(size: 9)).foregroundStyle(T.dim).accessibilityIdentifier("snd-status") }
            Text(tr("Обычно голос звучит с телефона. Включишь здесь — говорят часы, а телефон молчит, пока он на связи с ними."))
                .font(.system(size: 9)).foregroundStyle(T.faint)
        }
        .navigationTitle(tr("Звук"))
        .task {
            #if DEBUG
            // В эмуляторе звук не слышно: экран сам играет бип при открытии и пишет результат в настройки,
            // чтобы проверка шла без нажатий (нажатия по кнопкам в плеере XCUITest на часах не всегда доходят).
            status = WatchCues.shared.playPreview()
            #endif
        }
    }
}
