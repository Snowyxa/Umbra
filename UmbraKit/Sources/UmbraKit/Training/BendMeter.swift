import Foundation

/// The Bend-O-Meter: how well the whole body was stretched in the last week, 0–100.
///
/// Five regions count the same, so stretching only your hamstrings never gets you to 100.
/// About 5 minutes a week per muscle group is where flexibility gains level off (Thomas 2018),
/// so that's a full region. Older days fade out, so it drops when you stop.
public enum BendMeter {
    public enum Region: String, CaseIterable, Identifiable, Sendable {
        case shoulders = "Shoulders", back = "Back", hips = "Hips", legs = "Legs", ankles = "Ankles"

        public var id: String { rawValue }
        var areas: Set<BodyArea> {
            switch self {
            case .shoulders: return [.neck, .shoulders, .chest]
            case .back: return [.upperBack, .lowerBack]
            case .hips: return [.hips, .glutes]
            case .legs: return [.hamstrings, .quads]
            case .ankles: return [.calves, .ankles]
            }
        }
    }

    public struct Reading: Equatable, Sendable {
        public var regions: [Region: Double]
        public var score: Int
        public var stretchedToday: Bool

        /// The region that needs it most.
        public var stiffest: Region { Region.allCases.min { (regions[$0] ?? 0) < (regions[$1] ?? 0) } ?? .hips }

        public var word: String {
            switch score {
            case ..<15: return "Stiff as a board"
            case ..<40: return "Waking up"
            case ..<65: return "Loosening up"
            case ..<85: return "Bendy"
            default: return "Full bend"
            }
        }
    }

    static let fullSeconds = 300.0

    public static func reading(_ log: TrainingLog, today: DayKey, calendar: Calendar) -> Reading {
        var seconds: [Region: Double] = [:]
        var today_ = false
        for back in 0..<7 {
            let day = today.adding(days: -back, calendar: calendar)
            // Today counts full, six days ago for less than half.
            let weight = 1 - Double(back) * 0.09
            for entry in log.entries(on: day, calendar: calendar) where entry.isStretch {
                if back == 0 { today_ = true }
                for stretch in stretches(of: entry) {
                    let time = Double(stretch.seconds * (stretch.perSide ? 2 : 1)) * weight
                    for region in Region.allCases where !region.areas.isDisjoint(with: stretch.areas) { seconds[region, default: 0] += time }
                }
            }
        }
        var regions: [Region: Double] = [:]
        for region in Region.allCases { regions[region] = min(1, (seconds[region] ?? 0) / fullSeconds) }
        let score = Int((regions.values.reduce(0, +) / Double(Region.allCases.count) * 100).rounded())
        return Reading(regions: regions, score: score, stretchedToday: today_)
    }

    private static func stretches(of entry: TrainingLog.Entry) -> [Stretch] {
        if let ids = entry.stretchIDs { return ids.compactMap(StretchLibrary.stretch) }
        return StretchLibrary.routines.first { $0.title == entry.title }?.stretches ?? []
    }

    public static let dailyID = "daily"

    /// Today's full-body routine: one stretch for every region, two for the stiffest, about 8 minutes.
    /// It turns through the choices by day, skips what an injury doesn't like and never stretches hypermobile joints.
    public static func daily(_ reading: Reading, care: TrainingCare, day: Int) -> StretchRoutine {
        let choices: [Region: [String]] = [
            .shoulders: ["doorway-chest", "cross-body", "neck-side"],
            .back: ["cat-cow", "open-book", "thread-needle", "child-pose"],
            .hips: ["hip-flexor", "figure-four", "butterfly", "pigeon"],
            .legs: ["hamstring-standing", "quad-standing", "forward-fold"],
            .ankles: ["calf-wall", "ankle-rocks"]
        ]
        let avoid = avoided(care)
        var ids: [String] = []
        for region in Region.allCases {
            let safe = (choices[region] ?? []).filter { !avoid.contains($0) }
            guard !safe.isEmpty else { continue }
            ids.append(safe[abs(day) % safe.count])
            if region == reading.stiffest, safe.count > 1 { ids.append(safe[(abs(day) + 1) % safe.count]) }
        }
        return StretchRoutine(id: dailyID, title: "Daily bend", subtitle: "Head to toe, extra for your \(reading.stiffest.rawValue.lowercased())",
                              symbol: "figure.flexibility", stretchIDs: ids)
    }

    /// Stretches to leave out: on a sore spot (4 or more), or on joints that are already too mobile.
    public static func avoided(_ care: TrainingCare) -> Set<String> {
        var skip = Set<String>()
        let sore = Set(care.activeInjuries.filter { $0.pain >= 4 }.flatMap(\.area.bodyAreas))
        let sorest = sore.union(care.profile.hypermobile)
        for stretch in StretchLibrary.all where stretch.areas.first.map(sorest.contains) ?? false { skip.insert(stretch.id) }
        // Deep knee bends hide in some hip stretches.
        if care.activeInjuries.contains(where: { $0.area == .knee && $0.pain >= 3 }) { skip.formUnion(["pigeon", "deep-squat", "child-pose", "quad-standing"]) }
        return skip
    }
}
