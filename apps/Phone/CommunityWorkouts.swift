import SwiftUI

// «Тренировки пользователей» (перенос /workouts/users): то, что люди собрали сами и открыли для всех.

struct CommunityWorkout: Decodable, Identifiable, Hashable {
    let id: String, name: String, authorName: String
    let durationMinutes: Int, difficulty: Int, cycles: Int, exercises: Int
    let inCatalog: Bool
}

extension API {
    func communityWorkouts() async throws -> [CommunityWorkout] {
        try JSONDecoder().decode([CommunityWorkout].self, from: try await get("v1/workouts/community"))
    }
    /// Кто видит свою тренировку: PRIVATE (только я) или PUBLIC (открыта всем). В общий каталог выпускает только владелец приложения (на сайте).
    func setVisibility(workoutId: String, _ visibility: String) async throws {
        _ = try await send("PATCH", "v1/workouts/\(workoutId)/visibility", body: try JSONSerialization.data(withJSONObject: ["visibility": visibility]))
    }
}

struct CommunityWorkoutsView: View {
    @ObservedObject var m: Model
    @State private var rows: [CommunityWorkout] = []
    @State private var loaded = false
    @State private var error = ""

    var body: some View {
        List {
            Text(tr("Их собрали сами занимающиеся и открыли для всех. Это не готовые программы из каталога — тут кто во что горазд, и в этом весь смысл."))
                .font(.subheadline).foregroundStyle(T.textSecondary).listRowBackground(Color.clear)
            if !error.isEmpty { Text(error).foregroundStyle(.red).listRowBackground(Color.clear) }
            ForEach(rows) { w in
                Button { Task { try? await startWorkout(m, id: w.id, title: w.name) } } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(w.name).font(.system(size: 16, weight: .bold)).foregroundStyle(T.text)
                        Text(tf("%@ мин · %@ упр. · %@", w.durationMinutes, w.exercises, w.cycles > 1 ? tf("%@ круга", w.cycles) : tr("1 круг")))
                            .font(.caption).foregroundStyle(T.textSecondary)
                        HStack(spacing: 8) {
                            Text(w.authorName).font(.caption.weight(.semibold)).foregroundStyle(T.accent)
                            if w.inCatalog { Text(tr("в каталоге")).font(.caption2.weight(.bold)).foregroundStyle(T.textSecondary) }
                        }
                    }
                }.listRowBackground(T.surface).accessibilityIdentifier("community-\(w.name)")
            }
            if loaded && rows.isEmpty && error.isEmpty {
                Text(tr("Пока никто ничего не открыл. Собери свою и опубликуй первым.")).foregroundStyle(T.textSecondary).listRowBackground(Color.clear).accessibilityIdentifier("community-empty")
            }
        }
        .scrollContentBackground(.hidden).background(T.bg).navigationTitle(tr("Тренировки пользователей")).navigationBarTitleDisplayMode(.inline)
        .task { do { rows = try await API.shared.communityWorkouts(); error = "" } catch { self.error = error.localizedDescription }; loaded = true }
    }
}
