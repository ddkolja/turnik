import Foundation
import Testing
@testable import TurnikEngine

@Suite struct OutsideWorkoutTests {
    private let t = Date(timeIntervalSince1970: 1_800_000_000)
    private func w(_ from: Double, _ to: Double) -> OutsideWorkout {
        OutsideWorkout(id: UUID(), start: t.addingTimeInterval(from * 60), end: t.addingTimeInterval(to * 60), seconds: Int((to - from) * 60))
    }

    @Test func rideIsSavedOnce() {
        let ride = w(0, 90)
        #expect(outsideToSave([ride], sent: [], taken: []) == [ride])
        #expect(outsideToSave([ride], sent: [ride.id], taken: []).isEmpty)
    }
    /// Одну поездку записали и часы, и Strava — в дневнике одна.
    @Test func sameRideFromTwoApps() {
        let watch = w(0, 90), strava = w(1, 88)
        #expect(outsideToSave([strava, watch], sent: [], taken: []) == [watch])
        #expect(outsideToSave([strava, watch], sent: [watch.id], taken: []).isEmpty)
    }
    /// Во время занятия в Turnik шла и запись «Тренировки» на часах — вторую не берём; занятие рядом по времени берём.
    @Test func ownWorkoutWins() {
        let taken = [(start: t, end: t.addingTimeInterval(40 * 60))], next = w(38, 70)
        #expect(outsideToSave([w(2, 41), next], sent: [], taken: taken) == [next])
    }
    @Test func accidentalStartIsIgnored() { #expect(outsideToSave([w(0, 0.5)], sent: [], taken: []).isEmpty) }
    /// Минутный подход посреди полуторачасовой поездки не выбрасывает поездку из дневника.
    @Test func shortOwnWorkoutDoesNotHideLongRide() {
        let ride = w(0, 90)
        let taken = [(start: t.addingTimeInterval(30 * 60), end: t.addingTimeInterval(31 * 60))]
        #expect(outsideToSave([ride], sent: [], taken: taken) == [ride])
    }
    /// Силовую часы пишут поверх занятия в Turnik (с разминкой и сборами) — второй раз она не берётся.
    @Test func strengthAroundOwnWorkoutIsTheSameOne() {
        let gym = OutsideWorkout(id: UUID(), start: t, end: t.addingTimeInterval(40 * 60), seconds: 40 * 60, gym: true)
        let taken = [(start: t.addingTimeInterval(10 * 60), end: t.addingTimeInterval(20 * 60))]
        #expect(outsideToSave([gym], sent: [], taken: taken).isEmpty)
    }
}
