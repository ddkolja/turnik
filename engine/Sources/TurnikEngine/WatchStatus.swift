import Foundation

/// Три независимых статуса часов во время тренировки. «Подключено» не обещает пульс:
/// связь, сеанс тренировки на часах и сами замеры — отдельные звенья, и видно, на каком порвалось.
public struct WatchStatus: Equatable, Sendable {
    public enum Level: String, Sendable { case on, wait, off }
    public var link: Level, session: Level, pulse: Level
    public init(link: Level, session: Level, pulse: Level) { self.link = link; self.session = session; self.pulse = pulse }

    /// `session`: идёт ли сеанс на часах; nil — часы ещё не сообщали.
    public init(appInstalled: Bool, reachable: Bool, session: Bool?, lastSample: Date?, now: Date) {
        link = reachable ? .on : appInstalled ? .wait : .off
        self.session = session.map { $0 ? .on : .off } ?? .wait
        pulse = lastSample.map { now.timeIntervalSince($0) < 60 } == true ? .on : .wait
    }
}
