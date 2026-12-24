import Foundation

/// Umbra Age: how old your body behaves, from the habits that large studies tie to how long people live.
/// The same idea as WHOOP Age (Healthspan), built only from published research.
///
/// How it works:
/// 1. Average each habit over your last 180 days (at least 21 recorded days).
/// 2. Turn each one into a mortality hazard ratio (HR) against a typical reference person, using the
///    dose-response numbers from the papers below.
/// 3. Turn each HR into years with the Gompertz law: adult death risk rises about 9 % per year of age
///    (doubling every ~8 years), so years = ln(HR) / ln(1.09).
/// 4. Umbra Age = your age + the sum, with each habit capped so one estimate can't run away.
///
/// Sources:
/// - Sleep duration: Yin et al., J Am Heart Assoc 2017 — per hour under 7 h RR 1.06, per hour over 7 h RR 1.13.
/// - Sleep regularity: Windred et al., SLEEP 2024 (UK Biobank, Sleep Regularity Index) — least regular
///   fifth (SRI ≈ 60) HR 1.53 vs the median (SRI ≈ 81); most regular ≈ 0.90.
/// - Cardio fitness: Kodama et al., JAMA 2009 — each 1 MET (3.5 ml/kg/min) higher VO₂max RR 0.87;
///   reference = FRIEND registry 50th percentile for your age and sex (Kaminsky et al., Mayo Clin Proc 2015).
///   Capped at 3 METs either side: the benefit flattens at the top (Mandsager et al., JAMA Netw Open 2018).
///   Umbra's VO₂max comes from your resting heart rate (Uth), so resting HR is not counted again.
/// - Activity: Arem et al., JAMA Intern Med 2015 — moderate-to-vigorous activity (vigorous counts double):
///   none 1.00, 75 min/wk 0.80, 150 0.69, 300 0.63, 450+ 0.61. Reference = 150 min/wk.
/// - Steps: Banach et al., Eur J Prev Cardiol 2023 — each 1 000 steps/day HR 0.85, up to the plateau
///   (Paluch et al., Lancet Public Health 2022: ~10 000 under 60, ~8 000 from 60). Reference 7 000.
/// - Strength training: Momma et al., Br J Sports Med 2022 — J-shaped, lowest risk ~40 min/wk (RR 0.83).
///
/// Not medical advice: it's a population average applied to you, from estimated inputs.
public enum UmbraAge {
    public static let windowDays = 180
    /// Gompertz: hazard ratio per year of age.
    public static let hazardPerYear = 1.09

    public struct Factor: Equatable, Sendable, Identifiable {
        public var name: String
        /// "7.4 h", "SRI 84", "52 ml/kg/min"
        public var value: String
        /// What a typical person of your age has: "7 h"
        public var reference: String
        /// Years added (+) or taken off (−).
        public var years: Double
        public var id: String { name }
    }

    public struct Result: Equatable, Sendable {
        public var age: Double
        public var chronologicalAge: Double
        public var factors: [Factor]
        /// Nights it's based on. Until 90 it can still move a lot.
        public var nights: Int
        /// Umbra Age minus your real age.
        public var difference: Double { age - chronologicalAge }
    }

    /// Nights with sleep recorded.
    public static func nights(in days: [DaySummary]) -> Int { days.filter { !$0.isDemo && $0.sleep != nil }.count }

    public static func years(fromHazardRatio ratio: Double) -> Double {
        guard ratio > 0 else { return 0 }
        return log(ratio) / log(hazardPerYear)
    }

    /// - Parameters:
    ///   - days: recorded days, any order (demo days are ignored).
    ///   - age: your age in years (decimal is fine).
    public static func calculate(days: [DaySummary], age: Double, sex: Sex, now: Date, calendar: Calendar) -> Result? {
        let cutoff = calendar.date(byAdding: .day, value: -windowDays, to: now) ?? now
        let recent = days.filter { !$0.isDemo && $0.day.startDate(in: calendar) >= cutoff }
        let nights = Self.nights(in: recent)
        guard nights >= Calibration.umbraAgeNights else { return nil }

        var factors: [Factor] = []

        // Sleep duration.
        let hours = recent.compactMap(\.sleepHours).filter { $0 > 2 }
        if hours.count >= 14 {
            let mean = hours.reduce(0, +) / Double(hours.count)
            factors.append(Factor(name: "Hours of sleep", value: String(format: "%.1f h", mean), reference: "7 h",
                                  years: capped(years(fromHazardRatio: sleepDurationRatio(hours: mean)), 3)))
        }

        // Sleep regularity.
        if let sri = sleepRegularityIndex(nights: recent.compactMap(\.sleep), calendar: calendar) {
            factors.append(Factor(name: "Sleep consistency", value: "SRI \(Int(sri.rounded()))", reference: "SRI 81",
                                  years: capped(years(fromHazardRatio: regularityRatio(sri: sri)), 3)))
        }

        // Cardio fitness.
        let vo2 = recent.compactMap(\.vo2Max)
        if vo2.count >= 7 {
            let mean = vo2.reduce(0, +) / Double(vo2.count)
            let reference = referenceVO2Max(age: age, sex: sex)
            let mets = max(-3, min(3, (mean - reference) / 3.5))
            factors.append(Factor(name: "VO₂ max", value: "\(Int(mean.rounded())) ml/kg/min",
                                  reference: "\(Int(reference.rounded())) ml/kg/min",
                                  years: years(fromHazardRatio: pow(0.87, mets))))
        }

        // Moderate-to-vigorous activity from heart-rate zones (2–3 moderate, 4–5 vigorous). A day holds zones 1–5.
        let zoneDays = recent.compactMap(\.zoneMinutes).filter { $0.count == 5 }
        if zoneDays.count >= 14 {
            let perDay = zoneDays.map { Double($0[1] + $0[2]) + 2 * Double($0[3] + $0[4]) }
            let weekly = perDay.reduce(0, +) / Double(perDay.count) * 7
            factors.append(Factor(name: "Time in zones 2–5", value: "\(Int(weekly.rounded())) min/wk", reference: "150 min/wk",
                                  years: capped(years(fromHazardRatio: activityRatio(weeklyMinutes: weekly) / activityRatio(weeklyMinutes: 150)), 4)))
        }

        // Steps (iPhone): only when most days have them.
        let steps = recent.compactMap(\.steps).filter { $0 > 0 }
        if steps.count >= 14, Double(steps.count) >= Double(recent.count) * 0.5 {
            let mean = Double(steps.reduce(0, +)) / Double(steps.count)
            factors.append(Factor(name: "Daily steps", value: "\(Int(mean.rounded()))", reference: "7000",
                                  years: capped(years(fromHazardRatio: stepsRatio(steps: mean, age: age)), 2)))
        }

        // Strength training.
        if recent.count >= 14 {
            let minutes = recent.flatMap(\.activities).filter { $0.kind == .weightlifting }
                .reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 60 }
            let weekly = minutes / Double(recent.count) * 7
            factors.append(Factor(name: "Strength training", value: "\(Int(weekly.rounded())) min/wk", reference: "none",
                                  years: years(fromHazardRatio: strengthRatio(weeklyMinutes: weekly))))
        }

        guard !factors.isEmpty else { return nil }
        let total = factors.reduce(0) { $0 + $1.years }
        return Result(age: age + max(-10, min(10, total)), chronologicalAge: age, factors: factors, nights: nights)
    }

    // MARK: - Dose-response curves (relative to the reference person, except activity)

    /// Yin 2017: RR 1.06 per hour under 7 h, 1.13 per hour over.
    public static func sleepDurationRatio(hours: Double) -> Double {
        hours < 7 ? pow(1.06, 7 - hours) : pow(1.13, hours - 7)
    }

    /// Windred 2024: 1.0 at the median SRI 81, 1.53 at SRI 60 (least regular fifth), 0.90 at 87+.
    public static func regularityRatio(sri: Double) -> Double {
        interpolate(sri, [(60, 1.53), (81, 1.0), (87, 0.90)])
    }

    /// Arem 2015, vs. doing nothing. Weekly MVPA minutes, vigorous counted double.
    public static func activityRatio(weeklyMinutes: Double) -> Double {
        interpolate(weeklyMinutes, [(0, 1.0), (75, 0.80), (150, 0.69), (300, 0.63), (450, 0.61)])
    }

    /// Banach 2023: HR 0.85 per 1 000 steps, from 7 000 up to the age plateau (and down to 3 000).
    public static func stepsRatio(steps: Double, age: Double) -> Double {
        let plateau = age >= 60 ? 8000.0 : 10000.0
        let used = max(3000, min(plateau, steps))
        return pow(0.85, (used - 7000) / 1000)
    }

    /// Momma 2022: J-shaped, lowest at ~40 min/wk, no benefit left past ~140 min/wk.
    public static func strengthRatio(weeklyMinutes: Double) -> Double {
        interpolate(weeklyMinutes, [(0, 1.0), (40, 0.83), (60, 0.85), (130, 0.90), (140, 1.0)])
    }

    /// FRIEND registry 50th percentile VO₂max (treadmill), by decade.
    public static func referenceVO2Max(age: Double, sex: Sex) -> Double {
        let men: [(Double, Double)] = [(25, 48.0), (35, 42.4), (45, 37.8), (55, 32.6), (65, 28.2), (75, 24.4)]
        let women: [(Double, Double)] = [(25, 37.6), (35, 30.9), (45, 27.9), (55, 24.2), (65, 20.7), (75, 18.3)]
        return interpolate(age, sex == .male ? men : women)
    }

    /// Sleep Regularity Index (Phillips et al. 2017): the chance of being in the same state (asleep or
    /// awake) at the same clock minute on two days in a row, scaled to −100…100. Needs 7 pairs of
    /// back-to-back nights. Asleep = from bedtime + time to fall asleep until wake time.
    public static func sleepRegularityIndex(nights: [SleepDetail], calendar: Calendar) -> Double? {
        // One night per wake day; the longest wins (a nap is not the night).
        var byDay: [DayKey: SleepDetail] = [:]
        for night in nights where night.asleepMinutes >= 120 {
            let key = DayKey(night.wakeTime, calendar: calendar)
            if (byDay[key]?.asleepMinutes ?? 0) < night.asleepMinutes { byDay[key] = night }
        }
        func asleep(_ night: SleepDetail, frameStart: Date) -> [Bool] {
            let start = night.bedtime.addingTimeInterval(Double(night.latencyMinutes) * 60)
            return (0..<1440).map { minute in
                let time = frameStart.addingTimeInterval(Double(minute) * 60)
                return time >= start && time < night.wakeTime
            }
        }
        var scores: [Double] = []
        for (key, night) in byDay {
            let previousKey = key.adding(days: -1, calendar: calendar)
            guard let previous = byDay[previousKey] else { continue }
            // Frames run noon to noon, ending at noon of each wake day.
            let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: key.startDate(in: calendar)) ?? key.startDate(in: calendar)
            let today = asleep(night, frameStart: noon.addingTimeInterval(-86400))
            let before = asleep(previous, frameStart: noon.addingTimeInterval(-2 * 86400))
            let same = zip(today, before).filter { $0 == $1 }.count
            scores.append(200 * Double(same) / 1440 - 100)
        }
        guard scores.count >= 7 else { return nil }
        return scores.reduce(0, +) / Double(scores.count)
    }

    // MARK: - Helpers

    static func capped(_ value: Double, _ limit: Double) -> Double { max(-limit, min(limit, value)) }

    /// Straight lines between points; flat beyond the ends.
    static func interpolate(_ x: Double, _ points: [(Double, Double)]) -> Double {
        guard let first = points.first, let last = points.last else { return 1 }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        for (a, b) in zip(points, points.dropFirst()) where x <= b.0 {
            return a.1 + (b.1 - a.1) * (x - a.0) / (b.0 - a.0)
        }
        return last.1
    }
}
