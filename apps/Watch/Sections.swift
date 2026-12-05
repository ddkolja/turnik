import SwiftUI
import Charts

/// Разделы часов — те же, что на телефоне: Тренировки, Упражнения, Дневник, Лента, Прогресс, Профиль.
/// Листаются вертикально (колесом); тренировка идёт в своём стеке (`WatchRoot`).
struct WatchHome: View {
    @ObservedObject var m: Model
    var body: some View {
        TabView {
            NavigationStack { WatchLibrary(m: m) }.tag(0)
            NavigationStack { WatchExercises() }.tag(1)
            NavigationStack { WatchDiary() }.tag(2)
            NavigationStack { WatchFeed() }.tag(3)
            NavigationStack { WatchProgress() }.tag(4)
            NavigationStack { WatchProfile() }.tag(5)
        }.tabViewStyle(.verticalPage)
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
}

struct WatchExercises: View {
    @State private var all: [WExercise] = []
    @State private var query = ""
    @State private var loaded = false
    @State private var error = ""
    private var rows: [WExercise] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let src = q.isEmpty ? all : all.filter { $0.nameRu.lowercased().contains(q) || $0.nameEn.lowercased().contains(q) || $0.muscleGroupPrimary.lowercased().contains(q) }
        return Array(src.prefix(80))
    }
    var body: some View {
        List {
            Loading(loaded: loaded, empty: rows.isEmpty, error: error, emptyText: tr("Ничего не найдено"))
            ForEach(rows) { e in
                NavigationLink { WatchExerciseCard(e: e) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppLang.code == "en" ? e.nameEn : e.nameRu).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                        Text("\(e.muscleGroupPrimary) · \(e.difficulty) ★").font(.caption2).foregroundStyle(T.dim)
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
                Text("\(e.muscleGroupPrimary) · \(e.difficulty) ★").font(.caption).foregroundStyle(T.accent)
                if !e.descriptionRu.isEmpty { Text(e.descriptionRu).font(.footnote) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.navigationTitle(AppLang.code == "en" ? e.nameEn : e.nameRu)
    }
}

// MARK: Дневник

private struct WSession: Decodable, Identifiable, Hashable {
    let id: String
    let workoutName: String?
    let startedAt: Date
    let durationSec: Int
    let kcal: Int?
    let hrAvg: Int?
}

struct WatchDiary: View {
    @State private var rows: [WSession] = []
    @State private var loaded = false
    @State private var error = ""
    var body: some View {
        List {
            Loading(loaded: loaded, empty: rows.isEmpty, error: error, emptyText: tr("Пока нет законченных тренировок"))
            ForEach(rows) { r in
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
        .navigationTitle(tr("Дневник"))
        .task { do { rows = try await WatchAPI.get("v1/history?limit=50", as: [WSession].self); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
        .refreshable { rows = (try? await WatchAPI.get("v1/history?limit=50", as: [WSession].self)) ?? rows }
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
        catch { self.error = error.localizedDescription }
    }
}

// MARK: Прогресс

private struct WDayStat: Decodable, Identifiable { let day: String; let workouts: Int; let seconds: Int; var id: String { day } }
private struct WStats: Decodable {
    let workouts: Int, totalSec: Int, kcal: Int, reps: Int, streakDays: Int
    let week: [WDayStat]
}

struct WatchProgress: View {
    @State private var s: WStats?
    @State private var error = ""
    var body: some View {
        List {
            if let s {
                row(tr("Тренировок"), "\(s.workouts)")
                row(tr("Дней подряд"), "\(s.streakDays)")
                row(tr("Время"), WatchAPI.minutes(s.totalSec))
                row(tr("Ккал"), "\(s.kcal)")
                row(tr("Повторов"), "\(s.reps)")
                if !s.week.isEmpty {
                    Chart(s.week) { d in BarMark(x: .value("d", String(d.day.suffix(2))), y: .value("min", d.seconds / 60)).foregroundStyle(T.accent) }
                        .frame(height: 70).listRowBackground(Color.clear)
                }
            } else if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
            else { ProgressView().frame(maxWidth: .infinity) }
        }
        .navigationTitle(tr("Прогресс"))
        .task {
            let tz = TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            do { s = try await WatchAPI.get("v1/stats?tz=\(tz)", as: WStats.self) } catch { self.error = error.localizedDescription }
        }
    }
    private func row(_ t: String, _ v: String) -> some View {
        HStack { Text(t).foregroundStyle(T.dim); Spacer(); Text(v).fontWeight(.bold).monospacedDigit() }.font(.footnote)
    }
}

// MARK: Профиль

private struct WProfile: Decodable {
    let displayName: String
    let email: String?
    let workouts: Int?
    let currentStreak: Int?
    var locale: String
    var weeklyGoal: Int?
}

struct WatchProfile: View {
    @State private var p: WProfile?
    @State private var error = ""
    var body: some View {
        List {
            if let p {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.displayName).font(.headline)
                    if let e = p.email, !e.isEmpty { Text(e).font(.caption2).foregroundStyle(T.dim) }
                }
                if let w = p.workouts { HStack { Text(tr("Тренировок")).foregroundStyle(T.dim); Spacer(); Text("\(w)").fontWeight(.bold) }.font(.footnote) }
                if let s = p.currentStreak { HStack { Text(tr("Дней подряд")).foregroundStyle(T.dim); Spacer(); Text("\(s)").fontWeight(.bold) }.font(.footnote) }
                Picker(tr("Язык"), selection: Binding(get: { p.locale }, set: { v in self.p?.locale = v; Task { await patch(["locale": v]); AppLang.code = v } })) {
                    Text("Русский").tag("ru"); Text("English").tag("en")
                }
                Stepper(value: Binding(get: { p.weeklyGoal ?? 3 }, set: { v in self.p?.weeklyGoal = v; Task { await patch(["weeklyGoal": v]) } }), in: 1...7) {
                    Text("\(tr("В неделю")): \(p.weeklyGoal ?? 3)").font(.footnote)
                }
                Text(tr("Остальные настройки профиля — на телефоне")).font(.caption2).foregroundStyle(T.dim)
            } else if !error.isEmpty { Text(error).font(.caption2).foregroundStyle(.red) }
            else { ProgressView().frame(maxWidth: .infinity) }
        }
        .navigationTitle(tr("Профиль"))
        .task { do { p = try await WatchAPI.get("v1/me", as: WProfile.self) } catch { self.error = error.localizedDescription } }
    }
    private func patch(_ f: [String: Any]) async {
        do { _ = try await Net.call("PATCH", "v1/me", body: try JSONSerialization.data(withJSONObject: f)) } catch { self.error = error.localizedDescription }
    }
}
