import Foundation

/// Темп человека на устройстве: пишется и читается локально, без сети; на сервер уходит то, что ещё не отправлено.
/// Сервер и устройство сливаются так, что неотправленное с устройства не затирается.
public struct PaceBook: Sendable, Equatable, Codable {
    public private(set) var entries: [String: LearnedPace] = [:]
    /// Что изменилось на устройстве и ещё не принято сервером.
    private var dirty: Set<String> = []
    public init() {}

    /// Ещё не отправленное: именно эти значения слать на сервер.
    public var unsent: [String: LearnedPace] { entries.filter { dirty.contains($0.key) } }

    /// После занятия: всё, что движок выдал в `learnedPace`; помечается только изменившееся.
    public mutating func record(_ learned: [String: LearnedPace]) {
        for (k, v) in learned where entries[k] != v { entries[k] = v; dirty.insert(k) }
    }

    /// Сервер принял отправленное. Если за время отправки значение изменилось, оно остаётся к отправке.
    public mutating func markSent(_ sent: [String: LearnedPace]) {
        for (k, v) in sent where entries[k] == v { dirty.remove(k) }
    }

    /// Ответ сервера: неотправленное с устройства главнее, остальное берём с сервера.
    public mutating func merge(server: [String: LearnedPace]) {
        for (k, v) in server where !dirty.contains(k) { entries[k] = v }
    }

    /// В расчёт времени подхода.
    public func apply(to options: inout RunOptions) { options.pace.learned = entries }
}
