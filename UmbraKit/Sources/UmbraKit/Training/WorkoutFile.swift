import Foundation

/// A workout as a TCX file: the format Strava, Garmin and TrainingPeaks open. The time, calories and heart rate; no route,
/// because the band has no GPS.
public enum WorkoutFile {
    public static func name(_ workout: ActivitySummary, calendar: Calendar) -> String {
        let time = calendar.dateComponents([.hour, .minute], from: workout.start)
        return "\(DayKey(workout.start, calendar: calendar))-\(String(format: "%02d%02d", time.hour ?? 0, time.minute ?? 0))-\(workout.kind.rawValue).tcx"
    }

    public static func tcx(_ workout: ActivitySummary, readings: [HeartReading]) -> String {
        let format = ISO8601DateFormatter()
        let start = format.string(from: workout.start)
        // One point per second is all the format can hold.
        var last: Int?
        let points = readings.filter { $0.time >= workout.start && $0.time <= workout.end && $0.bpm > 0 }
            .sorted { $0.time < $1.time }
            .filter { reading in
                let second = Int(reading.time.timeIntervalSince1970)
                defer { last = second }
                return second != last
            }
            .map { "<Trackpoint><Time>\(format.string(from: $0.time))</Time><HeartRateBpm><Value>\($0.bpm)</Value></HeartRateBpm></Trackpoint>" }
        let beats = workout.averageHeartRate > 0
            ? "<AverageHeartRateBpm><Value>\(workout.averageHeartRate)</Value></AverageHeartRateBpm><MaximumHeartRateBpm><Value>\(workout.maxHeartRate)</Value></MaximumHeartRateBpm>"
            : ""
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2">
        <Activities><Activity Sport="\(sport(workout.kind))"><Id>\(start)</Id>
        <Lap StartTime="\(start)"><TotalTimeSeconds>\(Int(workout.end.timeIntervalSince(workout.start)))</TotalTimeSeconds><DistanceMeters>0</DistanceMeters><Calories>\(max(0, Int(workout.calories.rounded())))</Calories>\(beats)<Intensity>Active</Intensity><TriggerMethod>Manual</TriggerMethod><Track>
        \(points.joined(separator: "\n"))
        </Track></Lap>
        <Notes>\(escaped(workout.kind.title)), from Umbra</Notes></Activity></Activities>
        </TrainingCenterDatabase>
        """
    }

    /// The format only knows these three.
    static func sport(_ kind: ActivitySummary.Kind) -> String {
        switch kind {
        case .running, .trailRunning: return "Running"
        case .cycling, .biking, .mountainBiking: return "Biking"
        default: return "Other"
        }
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
    }
}
