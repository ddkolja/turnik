import Foundation

/// Идущая тренировка. Пока она есть, часы показывают только её —
/// ни списков, ни вкладок: поднял руку и сразу видишь, что делать.
///
/// Ход тренировки сохраняется на часах, поэтому её можно продолжить после того,
/// как приложение выгрузили из памяти или часы перезагрузились — как на телефоне.
@MainActor
final class ActiveWorkout: ObservableObject {
    static let shared = ActiveWorkout()

    @Published var detail: WorkoutDetail?
    /// Свой номер у каждого запуска: по нему экран плеера пересоздаётся с чистого листа,
    /// иначе новая тренировка открывалась на экране итога от предыдущей.
    @Published var runId = UUID()
    /// С какого шага продолжить (и что уже сделано) — при обычном старте пусто
    @Published var resumeFrom: Snapshot?

    private let key = "turnik_progress"

    struct Snapshot: Codable {
        let detail: WorkoutDetail
        let idx: Int
        let elapsed: Int
        let lap: Int
        let done: [DoneRecord]
        let savedAt: Date
    }

    /// Одно выполненное упражнение в сохранённом виде
    struct DoneRecord: Codable {
        let stepId: String
        let exerciseId: String
        let name: String
        let reps: Int
        let seconds: Int
        let skipped: Bool
    }

    private init() {}

    func start(_ d: WorkoutDetail) {
        clearSaved()
        resumeFrom = nil
        runId = UUID()
        detail = d
    }

    /// Продолжить прерванную тренировку с того места, где она остановилась.
    func resume(_ snap: Snapshot) {
        resumeFrom = snap
        runId = UUID()
        detail = snap.detail
    }

    func stop() {
        clearSaved()
        resumeFrom = nil
        detail = nil
    }

    // MARK: - Сохранение хода

    func save(idx: Int, elapsed: Int, lap: Int, done: [DoneRecord]) {
        guard let detail else { return }
        let snap = Snapshot(detail: detail, idx: idx, elapsed: elapsed, lap: lap,
                            done: done, savedAt: Date())
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func clearSaved() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// Незаконченная тренировка, если она не старше суток: через сутки продолжать нечего.
    var saved: Snapshot? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data),
              Date().timeIntervalSince(snap.savedAt) < 86400,
              snap.idx < snap.detail.steps.count else { return nil }
        return snap
    }
}
