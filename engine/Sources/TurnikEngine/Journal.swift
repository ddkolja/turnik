import Foundation

/// Локальный журнал событий на устройстве: по строке JSON на событие, дописывается в конец.
/// Состояние тренировки восстанавливается как `reduce(plan, journal.events, now)`.
public final class Journal: @unchecked Sendable {
    private struct Row: Codable {
        var id: UUID, seq: Int, at: Double, k: String, reps: Int?, i: Int?, w: UUID?, p: Data?, f: String?, r2: Int?
    }

    /// nil — журнал только в памяти (файл не открылся).
    private let url: URL?
    private let lock = NSLock()
    private var all: [Event] = []
    private var ids = Set<UUID>()
    /// События по тренировкам и начало последней — чтобы экран не перебирал весь журнал (он растёт с каждым занятием).
    private var byWorkout: [UUID: [Event]] = [:]
    private var latestStart: Event?
    private func add(_ e: Event) {
        all.append(e); byWorkout[e.workout, default: []].append(e)
        if e.kind == .started, latestStart.map({ ($0.at, $0.seq) <= (e.at, e.seq) }) ?? true { latestStart = e }
    }
    /// false — пишется только в память: после перезапуска тренировку не восстановить.
    public var persistent: Bool { url != nil }

    /// Файл, а если он не открывается (нет места, нет доступа) — память. Не падает.
    public static func open(url: URL) -> Journal {
        (try? Journal(url: url)) ?? Journal()
    }

    private init() { url = nil }

    public init(url: URL) throws {
        self.url = url
        if let data = try? Data(contentsOf: url) {
            var good = Data()
            for line in data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true) {
                guard let r = try? JSONDecoder().decode(Row.self, from: Data(line)), let e = Journal.event(r) else { break } // оборванный хвост отбрасываем
                if ids.insert(e.id).inserted { add(e) }
                good.append(line); good.append(UInt8(ascii: "\n"))
            }
            if good != data {
                // Не затираем молча: исходный файл остаётся рядом (journal.jsonl.bak), чтобы тренировку можно было достать.
                try? data.write(to: url.appendingPathExtension("bak"), options: .atomic)
                try good.write(to: url, options: .atomic)
            }
        } else {
            try Data().write(to: url, options: .atomic)
        }
    }

    public var events: [Event] { lock.withLock { all } }
    /// Последняя начатая тренировка и её события.
    public var current: (workout: UUID, events: [Event])? {
        lock.withLock { latestStart.map { ($0.workout, byWorkout[$0.workout] ?? []) } }
    }
    public var lastSeq: Int { lock.withLock { all.map(\.seq).max() ?? 0 } }
    public var nextSeq: Int { lastSeq + 1 }
    public func events(after seq: Int) -> [Event] { events.filter { $0.seq > seq } }

    /// false — такое событие уже есть (идемпотентность по `id`).
    @discardableResult
    public func append(_ e: Event) throws -> Bool {
        try lock.withLock {
            guard ids.insert(e.id).inserted else { return false }
            guard let url else { add(e); return true }
            var line = try JSONEncoder().encode(Journal.row(e)); line.append(UInt8(ascii: "\n"))
            let h = try FileHandle(forWritingTo: url)
            defer { try? h.close() }
            try h.seekToEnd(); try h.write(contentsOf: line); try h.synchronize()
            add(e)
            return true
        }
    }

    private static func row(_ e: Event) -> Row {
        var reps: Int?, idx: Int?, payload: Data?, right: Int?
        let k: String
        switch e.kind {
        case .started: k = "started"
        case .paused: k = "paused"
        case .resumed: k = "resumed"
        case .stepCompleted(let r): k = "stepCompleted"; reps = r
        case .phaseSkipped: k = "phaseSkipped"
        case .timeAdjusted(let s): k = "timeAdjusted"; reps = s
        case .stepBack: k = "stepBack"
        case .restarted: k = "restarted"
        case .resultEdited(let i, let r): k = "resultEdited"; idx = i; reps = r
        case .sideRepsSet(let i, let l, let r): k = "sideRepsSet"; idx = i; reps = l; right = r
        case .resultRemoved(let i): k = "resultRemoved"; idx = i
        case .plannedRepsSet(let s, let r): k = "plannedRepsSet"; idx = s; reps = r
        case .planEdited(let ed): k = "planEdited"; payload = try? JSONEncoder().encode(ed)
        case .skipped(let r): k = "skipped"; reps = r
        case .finished: k = "finished"
        case .discarded: k = "discarded"
        case .summaryDismissed: k = "summaryDismissed"
        case .reopened: k = "reopened"
        }
        return Row(id: e.id, seq: e.seq, at: e.at.timeIntervalSince1970, k: k, reps: reps, i: idx, w: e.workout, p: payload, f: e.plan, r2: right)
    }

    private static func event(_ r: Row) -> Event? {
        let kind: EventKind
        switch r.k {
        case "started": kind = .started
        case "paused": kind = .paused
        case "resumed": kind = .resumed
        case "stepCompleted": kind = .stepCompleted(reps: r.reps ?? 0)
        case "phaseSkipped": kind = .phaseSkipped
        case "timeAdjusted": kind = .timeAdjusted(seconds: r.reps ?? 0)
        case "stepBack": kind = .stepBack
        case "restarted": kind = .restarted
        case "resultEdited": kind = .resultEdited(index: r.i ?? -1, reps: r.reps ?? 0)
        case "sideRepsSet": kind = .sideRepsSet(index: r.i ?? -1, left: r.reps ?? 0, right: r.r2 ?? 0)
        case "resultRemoved": kind = .resultRemoved(index: r.i ?? -1)
        case "plannedRepsSet": kind = .plannedRepsSet(step: r.i ?? -1, reps: r.reps ?? 0)
        case "planEdited":
            guard let d = r.p, let ed = try? JSONDecoder().decode(PlanEdit.self, from: d) else { return nil }
            kind = .planEdited(ed)
        case "skipped": kind = .skipped(reps: r.reps ?? 0)
        case "finished": kind = .finished
        case "discarded": kind = .discarded
        case "summaryDismissed": kind = .summaryDismissed
        case "reopened": kind = .reopened
        default: return nil
        }
        return Event(id: r.id, seq: r.seq, at: Date(timeIntervalSince1970: r.at), kind: kind, workout: r.w ?? UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)), plan: r.f)
    }
}
