import SwiftUI

// Программы (перенос /plans старого приложения): каталог, карточка с неделями и днями, начать/покинуть, избранное.

struct ProgramSummary: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let description: String
    let difficulty: Int
    let durationWeeks: Int
    let goal: String?
    let imageUrl: String?
}
struct DayWorkout: Decodable, Hashable { let id: String; let name: String; let minutes: Int; let exercises: Int }
struct ProgramDay: Decodable, Hashable { let number: Int; let rest: Bool; let workout: DayWorkout? }
struct ProgramWeek: Decodable, Hashable { let number: Int; let days: [ProgramDay] }
struct JoinedState: Decodable, Hashable { let currentWeek: Int; let currentDay: Int; var finished: Bool? }
struct ProgramDetail: Decodable {
    let id: String, name: String, description: String
    let difficulty: Int, durationWeeks: Int
    let goal: String?, imageUrl: String?
    let weeks: [ProgramWeek]
    let joined: JoinedState?
    let favorite: Bool
}

extension API {
    func programs() async throws -> [ProgramSummary] { try JSONDecoder().decode([ProgramSummary].self, from: try await get("v1/programs")) }
    /// День программы считается по календарю в поясе телефона: новый день — после 00:00.
    private var tzQuery: String { "tz=" + (TimeZone.current.identifier.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "UTC") }
    func program(_ id: String) async throws -> ProgramDetail { try JSONDecoder().decode(ProgramDetail.self, from: try await get("v1/programs/\(id)?\(tzQuery)")) }
    func joinProgram(_ id: String) async throws { _ = try await send("POST", "v1/programs/\(id)/join?\(tzQuery)", body: nil) }
    func leaveProgram(_ id: String) async throws { _ = try await send("DELETE", "v1/programs/\(id)/join", body: nil) }
}

enum ProgramLabels {
    static var difficulty: [Int: String] { [1: tr("Новичок"), 2: tr("Лёгкий"), 3: tr("Средний"), 4: tr("Продвинутый"), 5: tr("Эксперт")] }
    static var goals: [String: String] { ["LOSE_FAT": tr("Жиросжигание"), "GAIN_MUSCLE": tr("Набор массы"), "MAINTAIN": tr("Поддержание формы"), "STRENGTH": tr("Развитие силы"), "ENDURANCE": tr("Выносливость")] }
    static func weeks(_ n: Int) -> String { n % 10 == 1 && n % 100 != 11 ? tr("неделя") : (2...4).contains(n % 10) && !(12...14).contains(n % 100) ? tr("недели") : tr("недель") }
}

struct ProgramsView: View {
    @ObservedObject var m: Model
    @State private var list: [ProgramSummary] = []
    @State private var favs: Set<String> = []
    @State private var loaded = false
    @State private var error = ""

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                Text(tr("Программы тренировок на недели вперёд")).font(.subheadline).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("programs-error") }
                if !loaded && error.isEmpty { ProgressView().padding(30) }
                ForEach(list) { p in
                    ZStack(alignment: .topTrailing) {
                        NavigationLink { ProgramDetailView(m: m, id: p.id) { Task { await load() } } } label: { card(p) }.buttonStyle(.plain).accessibilityIdentifier("program-\(p.name)")
                        Button { Task { await toggle(p.id) } } label: {
                            Image(systemName: favs.contains(p.id) ? "heart.fill" : "heart").foregroundStyle(favs.contains(p.id) ? Color(red: 1, green: 0.28, blue: 0.34) : .white)
                                .frame(width: 36, height: 36).background(.black.opacity(0.35), in: Circle())
                        }.buttonStyle(.plain).accessibilityLabel(favs.contains(p.id) ? tr("Убрать из избранного") : tr("В избранное")).accessibilityIdentifier("pfav-\(p.name)").padding(12)
                    }
                }
                if loaded && list.isEmpty && error.isEmpty { Text(tr("Программ пока нет")).foregroundStyle(T.textSecondary) }
            }.padding(16)
        }
        .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Программы")).navigationBarTitleDisplayMode(.large)
        .task { await load() }
    }

    private func load() async {
        do { list = try await API.shared.programs(); favs = Set((try? await API.shared.favoriteIDs("programs")) ?? []); error = "" } catch { self.error = error.localizedDescription }
        loaded = true
    }

    private func card(_ p: ProgramSummary) -> some View {
        Color.clear.frame(height: 170).frame(maxWidth: .infinity)
            .background {
                if let u = p.imageUrl.flatMap({ API.shared.mediaURL($0) }) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { T.surface } } else { T.surface }
            }
            .overlay { LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.name.uppercased()).font(.system(size: 20, weight: .heavy)).foregroundStyle(.white)
                    Text(p.description).font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)).lineLimit(2).multilineTextAlignment(.leading)
                }.padding(14)
            }
            .overlay(alignment: .topLeading) {
                Text(tf("%@ нед. • %@", p.durationWeeks, ProgramLabels.difficulty[p.difficulty] ?? "\(p.difficulty)/5")).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5).background(.black.opacity(0.45), in: Capsule()).padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20)).contentShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(T.border, lineWidth: 1))
    }

    private func toggle(_ id: String) async {
        let was = favs.contains(id)
        if was { favs.remove(id) } else { favs.insert(id) }
        do { if try await API.shared.toggleFavorite("programs", id: id) { favs.insert(id) } else { favs.remove(id) } }
        catch { if was { favs.insert(id) } else { favs.remove(id) }; self.error = errorText(error) }
    }
}

struct ProgramDetailView: View {
    @ObservedObject var m: Model
    let id: String
    var onChange: () -> Void
    @State private var d: ProgramDetail?
    @State private var week = 1
    @State private var error = ""
    @State private var askLeave = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let d {
                    hero(d)
                    Text(tr("О программе")).font(.system(size: 18, weight: .heavy))
                    Text(d.description).font(.system(size: 15)).foregroundStyle(T.textSecondary).accessibilityIdentifier("program-description")
                    cta(d)
                    Text(tr("План тренировок")).font(.system(size: 18, weight: .heavy))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(d.weeks, id: \.number) { w in
                                Button { week = w.number } label: {
                                    Text(tf("Неделя %@", w.number)).font(.system(size: 14, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(week == w.number ? T.accent : T.surface, in: Capsule()).foregroundStyle(week == w.number ? T.onAccent : T.text)
                                }.buttonStyle(.plain).accessibilityIdentifier("week-tab-\(w.number)")
                            }
                        }
                    }
                    ForEach(d.weeks.first { $0.number == week }?.days ?? [], id: \.number) { day in dayRow(day, d) }
                } else if error.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(40) }
                if !error.isEmpty { Text(error).foregroundStyle(.red).font(.caption).accessibilityIdentifier("program-error") }
            }.padding(16)
        }
        .background(T.bg.ignoresSafeArea()).navigationTitle(tr("Программа")).navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog(tr("Покинуть программу?"), isPresented: $askLeave, titleVisibility: .visible) {
            Button(tr("Покинуть"), role: .destructive) { Task { do { try await API.shared.leaveProgram(id); await load(); onChange() } catch { self.error = errorText(error) } } }
            Button(tr("Отмена"), role: .cancel) {}
        } message: { Text(tr("Ваш прогресс будет сброшен.")) }
    }

    private func load() async {
        do { let x = try await API.shared.program(id); d = x; week = x.joined?.currentWeek ?? week; error = "" } catch { self.error = error.localizedDescription }
    }

    private func hero(_ d: ProgramDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                badge(ProgramLabels.difficulty[d.difficulty] ?? "")
                if let g = d.goal, let l = ProgramLabels.goals[g] { badge(l) }
            }
            Text(d.name.uppercased()).font(.system(size: 26, weight: .heavy)).accessibilityIdentifier("program-title")
            Text(tf("%@ %@ тренировок", d.durationWeeks, ProgramLabels.weeks(d.durationWeeks))).font(.subheadline).foregroundStyle(T.textSecondary)
        }
    }

    private func badge(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 4).background(T.accent.opacity(0.18), in: Capsule()).foregroundStyle(T.accentText)
    }

    @ViewBuilder private func cta(_ d: ProgramDetail) -> some View {
        if let j = d.joined {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Ваш прогресс")).font(.system(size: 13, weight: .bold)).foregroundStyle(T.textSecondary)
                    Text(j.finished == true ? tr("Программа пройдена") : tf("Неделя %@ из %@ • День %@ из 7", j.currentWeek, d.durationWeeks, j.currentDay)).font(.system(size: 15, weight: .bold)).accessibilityIdentifier("program-progress")
                }
                Spacer()
                Button(tr("Покинуть")) { askLeave = true }.font(.system(size: 14, weight: .bold)).foregroundStyle(.red).accessibilityIdentifier("program-leave")
            }.padding(14).background(T.surface, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(T.border, lineWidth: 1))
        } else {
            Button { Task { do { try await API.shared.joinProgram(id); await load(); onChange() } catch { self.error = errorText(error) } } } label: {
                Text(tr("НАЧАТЬ ПРОГРАММУ")).font(.system(size: 16, weight: .heavy)).frame(maxWidth: .infinity).padding(.vertical, 15).background(T.accent, in: RoundedRectangle(cornerRadius: 16)).foregroundStyle(T.onAccent)
            }.buttonStyle(.plain).accessibilityIdentifier("program-join")
        }
    }

    private func dayRow(_ day: ProgramDay, _ d: ProgramDetail) -> some View {
        let cur = d.joined.map { $0.currentWeek == week && $0.currentDay == day.number } ?? false
        let past = d.joined.map { week < $0.currentWeek || (week == $0.currentWeek && day.number < $0.currentDay) } ?? false
        return HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(cur ? T.accent : past ? T.good.opacity(0.25) : T.surface).frame(width: 34, height: 34).overlay(Circle().stroke(cur ? T.accent : T.border, lineWidth: 1))
                if past { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(T.good) } else { Text("\(day.number)").font(.system(size: 14, weight: .bold)).foregroundStyle(cur ? .white : .primary) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(tf("День %@", day.number)).font(.system(size: 12, weight: .bold)).foregroundStyle(T.textSecondary)
                if day.rest || day.workout == nil {
                    Text(tr("День отдыха и восстановления")).font(.system(size: 14)).foregroundStyle(T.textSecondary).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        .background(T.surface, in: RoundedRectangle(cornerRadius: 12))
                } else if let w = day.workout {
                    Button { Task { do { try await startWorkout(m, id: w.id, title: w.name) } catch { self.error = error.localizedDescription } } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(w.name).font(.system(size: 15, weight: .bold)).foregroundStyle(T.text)
                                Text(tf("%@ мин • %@ упр.", w.minutes, w.exercises)).font(.caption).foregroundStyle(T.textSecondary)
                            }
                            Spacer(); Image(systemName: "play.fill").foregroundStyle(T.accent)
                        }.padding(12).background(T.surface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(cur ? T.accent : T.border, lineWidth: 1))
                    }.buttonStyle(.plain).accessibilityIdentifier("day-\(week)-\(day.number)")
                }
            }
        }
    }
}
