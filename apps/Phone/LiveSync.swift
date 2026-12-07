import Foundation
import TurnikEngine

/// Ход идущей тренировки на сервере (как в старом приложении): переживает переустановку и смену телефона.
/// Отправляем не чаще раза в 10 секунд и только когда что-то изменилось.
@MainActor
enum LiveSync {
    private struct Saved: Codable {
        var workout: UUID
        var plan: String      // base64: план как есть
        var journal: String   // base64: события тем же форматом, что идут на часы
        var title: String
        var at: Date
    }
    private static let key = "live.sent"   // тренировка, ход которой лежит на сервере
    private static var sentCount = 0
    private static var sentAt = Date.distantPast
    private static var busy = false

    static func update(state: WorkoutState, workout: UUID?, events: [Event], plan: Data?, title: String, waiting: Bool) {
        guard TokenStore.token != nil, !busy else { return }
        let d = UserDefaults.standard
        let active = state.status == .running || state.status == .paused
        if active {
            // Найденную тренировку, которую ещё не продолжили, не переписываем.
            guard !waiting, let workout, let plan, events.count != sentCount, Date().timeIntervalSince(sentAt) >= 10,
                  let journal = Wire.pack(.journal(events)),
                  let body = try? JSONEncoder().encode(Saved(workout: workout, plan: plan.base64EncodedString(), journal: journal.base64EncodedString(), title: title, at: Date()))
            else { return }
            busy = true; sentAt = Date()
            let count = events.count
            Task { @MainActor in
                if (try? await API.shared.send("PUT", "v1/live", body: body)) != nil { sentCount = count; d.set(workout.uuidString, forKey: key) }
                busy = false
            }
        } else if let sent = d.string(forKey: key), Date().timeIntervalSince(sentAt) >= 10 {
            busy = true; sentAt = Date(); sentCount = 0
            Task { @MainActor in
                if (try? await API.shared.send("DELETE", "v1/live?workout=\(sent)", body: nil)) != nil { d.removeObject(forKey: key) }
                busy = false
            }
        }
    }

    struct Found { let plan: Data; let events: [Event]; let title: String; let at: Date; let workout: UUID }

    /// Незаконченная тренировка с сервера, если она есть.
    static func find() async -> Found? {
        guard TokenStore.token != nil, let d = try? await API.shared.get("v1/live"), !d.isEmpty,
              let s = try? JSONDecoder().decode(Saved.self, from: d),
              let plan = Data(base64Encoded: s.plan), let j = Data(base64Encoded: s.journal),
              case .journal(let events)? = Wire.unpack(j), !events.isEmpty else { return nil }
        return Found(plan: plan, events: events, title: s.title, at: s.at, workout: s.workout)
    }

    /// Эта тренировка здесь уже закончена — на сервере ей делать нечего.
    static func forget(_ workout: UUID) {
        Task { _ = try? await API.shared.send("DELETE", "v1/live?workout=\(workout.uuidString)", body: nil) }
    }
}
