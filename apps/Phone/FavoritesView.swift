import SwiftUI

// Избранное (перенос /favorites): три вкладки — тренировки, программы, упражнения.

struct FavoritesView: View {
    @ObservedObject var m: Model
    private enum Tab: String, CaseIterable { case workouts = "Тренировки", plans = "Программы", exercises = "Упражнения" }
    @State private var tab: Tab = .workouts
    @State private var workouts: [WorkoutRow] = []
    @State private var programs: [ProgramSummary] = []
    @State private var exercises: [ExerciseItem] = []
    @State private var fw: Set<String> = []
    @State private var fp: Set<String> = []
    @State private var fe: Set<String> = []
    @State private var loaded = false
    @State private var error = ""

    private var myW: [WorkoutRow] { workouts.filter { fw.contains($0.id) } }
    private var myP: [ProgramSummary] { programs.filter { fp.contains($0.id) } }
    private var myE: [ExerciseItem] { exercises.filter { fe.contains($0.id) } }

    var body: some View {
        List {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { t in
                    Text("\(tr(t.rawValue)) \(count(t))").tag(t)
                }
            }.pickerStyle(.segmented).listRowBackground(Color.clear).accessibilityIdentifier("fav-tabs")
            if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear) }
            switch tab {
            case .workouts:
                ForEach(myW) { w in
                    Button { Task { do { try await startWorkout(m, w) } catch { self.error = error.localizedDescription } } } label: {
                        row(w.nameRu, tf("%@ мин • сложность %@", w.durationMinutes, w.difficulty), "dumbbell")
                    }.listRowBackground(T.surface).accessibilityIdentifier("favrow-\(w.slug)")
                }
                if loaded && myW.isEmpty { empty(tr("Ты ещё не добавил тренировки в избранное")) }
            case .plans:
                ForEach(myP) { p in
                    NavigationLink { ProgramDetailView(m: m, id: p.id) { Task { await load() } } } label: {
                        row(p.name, tf("%@ нед. • %@", p.durationWeeks, ProgramLabels.difficulty[p.difficulty] ?? ""), "calendar")
                    }.listRowBackground(T.surface).accessibilityIdentifier("favrow-\(p.name)")
                }
                if loaded && myP.isEmpty { empty(tr("Ты ещё не добавил программы в избранное")) }
            case .exercises:
                ForEach(myE) { e in
                    row(e.nameRu, ExLabels.muscle(e.muscleGroupPrimary), "figure.strengthtraining.traditional").listRowBackground(T.surface).accessibilityIdentifier("favrow-\(e.nameRu)")
                }
                if loaded && myE.isEmpty { empty(tr("Ты ещё не добавил упражнения в избранное")) }
            }
        }
        .scrollContentBackground(.hidden).background(T.bg).navigationTitle(tr("Избранное")).navigationBarTitleDisplayMode(.large)
        .task { await load() }
    }

    private func count(_ t: Tab) -> Int { switch t { case .workouts: myW.count; case .plans: myP.count; case .exercises: myE.count } }

    private func row(_ title: String, _ sub: String, _ icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(T.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text)
                Text(sub).font(.caption).foregroundStyle(T.textSecondary)
            }
        }
    }

    private func empty(_ t: String) -> some View {
        Text(t).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("fav-empty")
    }

    private func load() async {
        do {
            async let w = API.shared.workouts(), p = API.shared.programs(), e = API.shared.exerciseCatalog()
            async let iw = API.shared.favoriteIDs("workouts"), ip = API.shared.favoriteIDs("programs"), ie = API.shared.favoriteIDs("exercises")
            workouts = try await w; programs = try await p; exercises = try await e
            fw = Set(try await iw); fp = Set(try await ip); fe = Set(try await ie); error = ""
        } catch { self.error = error.localizedDescription }
        loaded = true
    }
}
