import Foundation
import Testing
@testable import Domain

struct ReminderPlannerTests {
    private let now = at("2026-06-10T07:00:00+06:00")

    private func plan(
        _ schedules: [DoseSchedule], logged: Set<DoseKey> = [], snoozes: [Snooze] = [],
        followUps: Bool = false, now: Date? = nil, calendar: Calendar = dhaka
    ) -> [PlannedNotification] {
        ReminderPlanner.plan(
            schedules: schedules, logged: logged, snoozes: snoozes, followUps: followUps,
            now: now ?? self.now, calendar: calendar)
    }

    private func key(_ id: UUID, _ hour: Int, on d: String = "2026-06-10") -> DoseKey {
        DoseKey(medicationID: id, day: day(d), time: time(hour))
    }

    @Test func sameMinuteIsOneNotification() {
        let first = plan([schedule(), schedule(), schedule()])[0]
        #expect(first.date == at("2026-06-10T08:00:00+06:00"))
        #expect(first.keys.count == 3)
    }

    @Test func staysUnderSystemLimitAndKeepsNearest() {
        let times = (6..<22).map { time($0) }
        let result = plan([schedule(times: times)], followUps: true)
        let reminders = result.filter { $0.kind != .runningOut }
        #expect(result.count <= ReminderPlanner.systemLimit)
        #expect(reminders.count == ReminderPlanner.reminderBudget)
        // 07:00-er follow-up, tarpor 08:00, 08:15, 09:00 ... majhe kichu bad pore na
        #expect(reminders.prefix(4).map(\.date) == [
            at("2026-06-10T07:15:00+06:00"), at("2026-06-10T08:00:00+06:00"),
            at("2026-06-10T08:15:00+06:00"), at("2026-06-10T09:00:00+06:00"),
        ])
    }

    @Test func warnsADayBeforeRemindersRunOut() throws {
        let result = plan([schedule()])
        let last = try #require(result.last { $0.kind == .reminder })
        let warning = try #require(result.first { $0.kind == .runningOut })
        #expect(last.date.timeIntervalSince(warning.date) == 86_400)
    }

    @Test func noWarningWhenCourseEnds() {
        let result = plan([schedule(end: "2026-06-12")])
        #expect(result.map(\.kind) == [.reminder, .reminder, .reminder])
    }

    @Test func sparseScheduleIsStillPlanned() {
        #expect(plan([schedule(.everyNDays(90))]).filter { $0.kind == .reminder }.count >= 4)
    }

    @Test func loggedDoseHasNoReminderOrFollowUp() {
        let id = UUID()
        let result = plan([schedule(id: id)], logged: [key(id, 8)], followUps: true)
        #expect(result[0].date == at("2026-06-11T08:00:00+06:00"))
    }

    @Test func takenEarlyThenEditedIsNotRemindedAgain() {
        let id = UUID()
        let edited = schedule(id: id, times: [time(8), time(20)], from: "2026-06-10T07:00:00+06:00")
        #expect(plan([edited], logged: [key(id, 8)])[0].date == at("2026-06-10T20:00:00+06:00"))
    }

    @Test func followUpOnlyCoversOpenDoses() throws {
        let a = UUID(), b = UUID()
        let result = plan(
            [schedule(id: a), schedule(id: b)], logged: [key(a, 8)], followUps: true,
            now: at("2026-06-10T08:05:00+06:00"))
        #expect(result[0].kind == .followUp)
        #expect(result[0].date == at("2026-06-10T08:15:00+06:00"))
        #expect(result[0].keys == [key(b, 8)])
    }

    @Test func followUpSurvivesMidnight() {
        let result = plan(
            [schedule(times: [time(23, 50)])], followUps: true, now: at("2026-06-11T00:01:00+06:00"))
        #expect(result[0].kind == .followUp)
        #expect(result[0].date == at("2026-06-11T00:05:00+06:00"))
    }

    @Test func snoozeReplacesFollowUpAndDropsLoggedDoses() {
        let a = UUID(), b = UUID()
        let now = at("2026-06-10T08:03:00+06:00")
        let snooze = Snooze(date: at("2026-06-10T08:13:00+06:00"), keys: [key(a, 8), key(b, 8)])
        let result = plan(
            [schedule(id: a), schedule(id: b)], logged: [key(a, 8)], snoozes: [snooze], followUps: true, now: now)
        #expect(result[0] == PlannedNotification(kind: .snooze, date: snooze.date, keys: [key(b, 8)]))
        #expect(result[1].date == at("2026-06-11T08:00:00+06:00"))
    }

    @Test func manySnoozesNeverExceedLimit() {
        let snoozes = (1...80).map { Snooze(date: now + Double($0), keys: [key(UUID(), 6)]) }
        #expect(plan([schedule()], snoozes: snoozes).count <= ReminderPlanner.systemLimit)
    }

    @Test func daylightSavingKeepsWallClock() {
        let dates = plan([schedule()], now: at("2026-03-07T12:00:00-05:00"), calendar: newYork).prefix(2).map(\.date)
        #expect(dates == [at("2026-03-08T08:00:00-04:00"), at("2026-03-09T08:00:00-04:00")])
    }

    @Test func nothingToPlan() {
        #expect(plan([]).isEmpty)
    }

    @Test func refillIsNextMorningAndFitsTheLimit() throws {
        func refill(_ now: String) -> Date? {
            ReminderPlanner.plan(
                schedules: [schedule(times: (6..<22).map { time($0) })], logged: [],
                snoozes: [Snooze(date: at(now) + 60, keys: [key(UUID(), 6)])], followUps: true,
                refillNeeded: true, now: at(now), calendar: dhaka
            ).reduce(into: (count: 0, date: Date?.none)) { result, item in
                result.count += 1
                if item.kind == .refill { result.date = item.date }
                #expect(result.count <= ReminderPlanner.systemLimit)
            }.date
        }
        #expect(refill("2026-06-10T09:00:00+06:00") == at("2026-06-10T10:00:00+06:00"))
        #expect(refill("2026-06-10T10:00:00+06:00") == at("2026-06-11T10:00:00+06:00"))
    }

    @Test func alarmsAreFewNearestAndKeepRingingOnes() {
        let id = UUID()
        let s = schedule(id: id, times: [time(6), time(8)])
        let result = ReminderPlanner.alarms(schedules: [s], logged: [], now: now, calendar: dhaka)
        #expect(result.upcoming.count == ReminderPlanner.alarmLimit)
        #expect(result.upcoming.first?.keys == [key(id, 8)])
        #expect(result.ringing.map(\.keys) == [[key(id, 6)]])

        let taken = ReminderPlanner.alarms(
            schedules: [s], logged: [key(id, 6), key(id, 8)], now: now, calendar: dhaka)
        #expect(taken.ringing.isEmpty)
        #expect(taken.upcoming.first?.date == at("2026-06-11T06:00:00+06:00"))
    }
}
