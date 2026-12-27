import Foundation
import UmbraKit

/// Everything needed to work out one recorded day. It reads and goes through a few million bytes from the band, so while
/// you're looking at Umbra this runs away from the screen's own thread (`AppModel.refresh`): scrolling never waits for it.
struct DayWork: Sendable {
    let day: DayKey
    let now: Date
    /// The day is still going on after midnight: it ends when you go to sleep.
    let isOpen: Bool
    /// Earlier real days, newest first.
    let history: [DaySummary]
    let profile: UserProfile
    let baselineSleepHours: Double
    let steps: Int?
    let journal: Journal
    let log: ActivityLog
    let plan: WeekPlan
    let calendar: Calendar
    let readings: ReadingStore
    let body: BodyStore

    func summary() -> DaySummary? {
        let dayStart = day.startDate(in: calendar)
        let windowStart = dayStart.addingTimeInterval(-12 * 3600)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        // Into the next day, to see when you went to bed: that's where this day ends.
        let searchEnd = min(dayEnd.addingTimeInterval(DayWindow.hoursIntoNextDay * 3600), now)

        let dayReadings = readings.readings(from: windowStart, to: searchEnd)
        let minutes = MinuteHeartRate.from(dayReadings)
        let bodySamples = body.samples(from: windowStart, to: searchEnd)

        // The middle of your last week: one odd night doesn't shift what counts as sleep.
        let resting = Statistics.percentile(Array(history.compactMap(\.restingHeartRate).prefix(7)), 0.5)
            ?? Statistics.percentile(minutes.map(\.bpm), 0.05)
            ?? 60
        var settings = ActivityDetector.Settings(
            restingHeartRate: resting,
            maxHeartRate: profile.maxHeartRate(on: now, calendar: calendar),
            sex: profile.sex
        )
        settings.habits = SleepHabits.learn(history, calendar: calendar)
        // With the band's motion, so lying awake on your phone isn't logged as sleep.
        let pieces = ActivityDetector.detect(MinuteHeartRate.withMotion(minutes, body: bodySamples), settings: settings, calendar: calendar)
        let activities = log.merged(with: pieces, minutes: minutes, settings: settings) { sessions in
            let found = sessions.map { activity -> ActivitySummary in
                guard !activity.kind.isRest else { return activity }
                var copy = activity
                copy.averageMotion = ActivityLabeler.motion(from: activity.start, to: activity.end, body: bodySamples)
                return copy
            }
            // Name detected workouts (tennis, gym…) from the ones you labelled before and your week plan.
            return ActivityLabeler.label(
                found,
                examples: log.manual, plan: plan,
                settings: .init(restingHeartRate: resting, maxHeartRate: settings.maxHeartRate),
                calendar: calendar
            )
        }
        var inputs = DayBuilder.Inputs(
            day: day, minutes: minutes, samples: dayReadings, activities: activities,
            profile: profile, baselineSleepHours: baselineSleepHours, history: history, now: now,
            steps: steps
        )
        inputs.body = bodySamples
        inputs.extras = body.extras(from: windowStart, to: searchEnd)
        inputs.journal = journal
        inputs.window = DayWindow.make(day: day, activities: activities, isOpen: isOpen, calendar: calendar)
        return DayBuilder.build(inputs, calendar: calendar)
    }
}
