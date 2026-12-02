import Testing
import Foundation
@testable import TurnikEngine

private func state(_ status: Status, seq: Int = 1) -> WorkoutState {
    var s = WorkoutState(); s.status = status; s.lastSeq = seq; return s
}
private func snap(_ status: Status, seq: Int) -> Snapshot { Snapshot(status: status, lastSeq: seq) }

@Suite("Согласование устройств (И-1…И-3)")
struct ReconcileTests {
    @Test("T-01: на часах пауза, телефон сообщил discarded → закрыть сеанс без записи")
    func remoteDiscardClosesPausedLocal() {
        let a = reconcile(local: state(.paused, seq: 5), healthSessionAlive: true, remote: snap(.discarded, seq: 6))
        #expect(a.contains(.apply(.discarded)))
        #expect(a.contains(.endHealthSession(save: false)))
    }

    @Test("remote finished → закрыть сеанс с записью и показать итог")
    func remoteFinishedClosesWithSave() {
        let a = reconcile(local: state(.running, seq: 5), healthSessionAlive: true, remote: snap(.finished, seq: 6))
        #expect(a.contains(.apply(.finished)))
        #expect(a.contains(.endHealthSession(save: true)))
    }

    @Test("И-3: промежуточные события не нужны — достаточно терминального снимка")
    func terminalSnapshotWorksWithGap() {
        let a = reconcile(local: state(.running, seq: 2), healthSessionAlive: true, remote: snap(.discarded, seq: 40))
        #expect(a.contains(.endHealthSession(save: false)))
        #expect(!a.contains(.requestJournal(afterSeq: 2)))
    }

    @Test("И-1: локально терминально, а сеанс HealthKit жив → закрыть")
    func localTerminalButSessionAlive() {
        let a = reconcile(local: state(.discarded, seq: 9), healthSessionAlive: true, remote: nil)
        #expect(a == [.endHealthSession(save: false)])
        let b = reconcile(local: state(.finished, seq: 9), healthSessionAlive: true, remote: nil)
        #expect(b == [.endHealthSession(save: true)])
    }

    @Test("И-1: сеанс жив при idle (сирота после падения) → закрыть без записи")
    func orphanSessionWhenIdle() {
        let a = reconcile(local: state(.idle, seq: 0), healthSessionAlive: true, remote: nil)
        #expect(a == [.endHealthSession(save: false)])
    }

    @Test("всё согласовано — действий нет")
    func nothingToDo() {
        #expect(reconcile(local: state(.running, seq: 5), healthSessionAlive: true, remote: snap(.running, seq: 5)).isEmpty)
        #expect(reconcile(local: state(.discarded, seq: 5), healthSessionAlive: false, remote: snap(.discarded, seq: 5)).isEmpty)
    }

    @Test("отстали на нетерминальном состоянии → запросить журнал с нашего seq")
    func behindRequestsJournal() {
        let a = reconcile(local: state(.running, seq: 3), healthSessionAlive: true, remote: snap(.running, seq: 8))
        #expect(a == [.requestJournal(afterSeq: 3)])
    }

    @Test("remote отстаёт от нас — ничего не делаем, он догонит сам")
    func remoteBehindIsIgnored() {
        #expect(reconcile(local: state(.running, seq: 8), healthSessionAlive: true, remote: snap(.running, seq: 3)).isEmpty)
    }

    @Test("итог на одном устройстве, «Готово» на другом (closed) → закрыть итог и здесь")
    func remoteClosedDismissesSummary() {
        let a = reconcile(local: state(.finished, seq: 7), healthSessionAlive: false, remote: snap(.closed, seq: 8))
        #expect(a == [.apply(.summaryDismissed)])
    }

    @Test("локальный терминал сильнее чужого running (чужое устаревшее)")
    func staleRemoteRunningDoesNotResurrect() {
        let a = reconcile(local: state(.discarded, seq: 9), healthSessionAlive: false, remote: snap(.running, seq: 4))
        #expect(a.isEmpty)
    }

    @Test("lastSeq в состоянии — номер последнего принятого события")
    func reduceTracksLastSeq() {
        let e = [Event(id: UUID(), seq: 1, at: .now, kind: .started), Event(id: UUID(), seq: 4, at: .now, kind: .paused)]
        #expect(reduce(plan: [], events: e, now: .now).lastSeq == 4)
    }

    @Test("оба уже терминальны — журнал не запрашиваем, даже если у соседа он длиннее")
    func terminalNeverRequestsJournal() {
        let a = reconcile(local: state(.discarded, seq: 7), healthSessionAlive: false, remote: snap(.discarded, seq: 12))
        #expect(a.isEmpty)
    }
}
