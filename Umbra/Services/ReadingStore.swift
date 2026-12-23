import Foundation
import UmbraKit

/// Saves every heart-rate reading to disk, one small file per day, and reads them back.
/// Writing is batched (every 2 minutes) so the band's once-a-second stream costs almost nothing.
/// Everything stays on the phone.
final class ReadingStore: @unchecked Sendable {
    private let folder: URL
    private let queue = DispatchQueue(label: "app.umbra.readings")
    private var pending: [HeartReading] = []
    private var lastFlush = Date()
    private let calendar: Calendar

    init(calendar: Calendar = .current, folderName: String = "Readings") {
        self.calendar = calendar
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func append(_ reading: HeartReading) {
        queue.async {
            self.pending.append(reading)
            if self.pending.count >= 120 || Date().timeIntervalSince(self.lastFlush) > 120 {
                self.flushLocked()
            }
        }
    }

    /// Writes anything still in memory (call when the app goes to the background).
    func flush() {
        queue.sync { flushLocked() }
    }

    /// Readings between two times, oldest first.
    func readings(from start: Date, to end: Date) -> [HeartReading] {
        queue.sync {
            flushLocked()
            var result: [HeartReading] = []
            var day = DayKey(start, calendar: calendar)
            let last = DayKey(end, calendar: calendar)
            while day <= last {
                if let data = try? Data(contentsOf: file(for: day)) {
                    result += HeartReadingCodec.decode([UInt8](data)).filter { $0.time >= start && $0.time < end }
                }
                day = day.adding(days: 1, calendar: calendar)
            }
            // Live and downloaded history can overlap: one reading per second.
            return HeartReadingMerge.deduplicated(result)
        }
    }

    /// Saves downloaded history right away (not batched): the band frees its memory
    /// only after this returns. Overlap with live readings is removed when reading back.
    /// Returns the days that got new readings.
    @discardableResult
    func saveNow(_ readings: [HeartReading]) -> Set<DayKey> {
        queue.sync {
            pending += readings
            flushLocked()
            return Set(readings.map { DayKey($0.time, calendar: calendar) })
        }
    }

    /// Days that have at least one saved reading.
    func recordedDays() -> Set<DayKey> {
        queue.sync {
            flushLocked()
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            return Set(names.compactMap(Self.day(fromFileName:)))
        }
    }

    /// How big a day's file is. Files only grow, so the same size means nothing was added.
    func bytes(on day: DayKey) -> Int {
        queue.sync { ((try? FileManager.default.attributesOfItem(atPath: file(for: day).path))?[.size] as? Int) ?? 0 }
    }

    /// Deletes everything (used by UI tests and "erase data").
    func eraseAll() {
        queue.sync {
            pending.removeAll()
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    private func flushLocked() {
        guard !pending.isEmpty else { return }
        let grouped = Dictionary(grouping: pending) { DayKey($0.time, calendar: calendar) }
        for (day, readings) in grouped {
            let url = file(for: day)
            let bytes = Data(HeartReadingCodec.encode(readings.sorted { $0.time < $1.time }))
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(bytes)
                try? handle.close()
            } else {
                try? bytes.write(to: url, options: .atomic)
            }
        }
        pending.removeAll(keepingCapacity: true)
        lastFlush = Date()
    }

    private func file(for day: DayKey) -> URL {
        folder.appendingPathComponent(String(format: "%04d-%02d-%02d.bin", day.year, day.month, day.day))
    }

    static func day(fromFileName name: String) -> DayKey? {
        let parts = name.replacingOccurrences(of: ".bin", with: "").split(separator: "-").compactMap { Int($0) }
        guard name.hasSuffix(".bin"), parts.count == 3 else { return nil }
        return DayKey(year: parts[0], month: parts[1], day: parts[2])
    }
}
