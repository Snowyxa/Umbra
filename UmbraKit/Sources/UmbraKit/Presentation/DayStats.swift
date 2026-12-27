import Foundation

/// The numbers the app shows, one line per day, as a table (CSV). Made from the same summaries and
/// metrics as the dashboard, so it says exactly what the screens say.
public enum DayStats {
    /// These have a column of their own further on.
    private static let metrics = DashboardMetric.allCases.filter { ![.bedtime, .wakeTime, .deepSleep, .remSleep, .averageStress].contains($0) }

    public static func csv(_ days: [DaySummary], calendar: Calendar) -> String {
        let real = days.filter { !$0.isDemo }.sorted { $0.day < $1.day }
        var header = ["Day"]
        header += metrics.map(title)
        header += ["Recovery nights compared", "Bedtime", "Wake time", "Light sleep (min)", "Deep sleep (min)", "REM sleep (min)",
                   "Awake in bed (min)", "Average stress (0-3)", "Activities"]
        let rows = real.map { day -> [String] in
            var row = [day.day.description]
            row += metrics.map { number($0.value(in: day)) }
            let sleep = day.sleep
            func clock(_ date: Date?) -> String { date.map { Format.clock($0, timeZone: calendar.timeZone, uses24Hour: true) } ?? "" }
            func whole(_ value: Int?) -> String { value.map(String.init) ?? "" }
            row += [whole(day.recoveryNights), clock(sleep?.bedtime), clock(sleep?.wakeTime), whole(sleep?.lightMinutes),
                    whole(sleep?.deepMinutes), whole(sleep?.remMinutes), whole(sleep.map { $0.inBedMinutes - $0.asleepMinutes }),
                    number(day.averageStress),
                    day.activities.filter { !$0.kind.isRest }.map {
                        "\($0.kind.title) \(clock($0.start)) \($0.durationMinutes) min avg \($0.averageHeartRate) strain \(number($0.strain))"
                    }.joined(separator: "; ")]
            return row
        }
        return ([header] + rows).map { $0.map(escaped).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    private static func title(_ metric: DashboardMetric) -> String {
        // One line is one day here, so the weekly metrics give that day's part.
        let name = metric.title.replacingOccurrences(of: " (weekly)", with: "").replacingOccurrences(of: " (hours)", with: "")
            .replacingOccurrences(of: "Hours of sleep", with: "Time asleep")
        switch metric.style {
        case .duration: return name + " (min)"
        case .percent: return name + " (%)"
        default: return metric.unit.isEmpty ? name : "\(name) (\(metric.unit))"
        }
    }

    /// One decimal, with a point. Empty when unknown, never a made-up 0.
    private static func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "" }
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded() && abs(rounded) < 1e9 ? String(Int(rounded)) : String(rounded)
    }

    private static func escaped(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
