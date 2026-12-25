import Foundation
import UmbraKit

/// Saves every heart-rate reading to disk, one small file per day, and reads them back.
/// Writing is batched (every 2 minutes) so the band's once-a-second stream costs almost nothing.
/// Everything stays on the phone.
final class ReadingStore: @unchecked Sendable {
    private let files: DayFiles
    private let queue = DispatchQueue(label: "app.umbra.readings")
    private var pending: [HeartReading] = []
    private var lastFlush = Date()
    private let calendar: Calendar

    init(calendar: Calendar = .current, folderName: String = "Readings") {
        self.calendar = calendar
        files = DayFiles(folderName: folderName, fileExtension: "bin")
    }

    func append(_ reading: HeartReading) {
        queue.async {
            self.pending.append(reading)
            // Also when the clock was set back.
            if abs(Date().timeIntervalSince(self.lastFlush)) > 120 { self.flushLocked() }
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
            // Live and downloaded history can overlap: one reading per second.
            return HeartReadingMerge.deduplicated(files.load(from: start, to: end, calendar: calendar) { bytes in
                HeartReadingCodec.decode(bytes).filter { $0.time >= start && $0.time < end }
            })
        }
    }

    /// Saves downloaded history right away (not batched): the band frees its memory
    /// only after this returns. Overlap with live readings is removed when reading back.
    /// Returns the days that got new readings, or nil when it isn't all on disk.
    func saveNow(_ readings: [HeartReading]) -> Set<DayKey>? {
        queue.sync {
            flushLocked()
            return write(readings).isEmpty ? Set(byDay(readings).keys) : nil
        }
    }

    /// Adds readings from the raw data, keeping one per second, so re-reading never makes the files grow twice.
    /// Returns the days that were written.
    func merge(_ readings: [HeartReading]) -> Set<DayKey> {
        queue.sync {
            flushLocked()
            var days = Set<DayKey>()
            for (day, some) in byDay(readings) {
                guard let old = files.read(day) else { continue }
                let all = HeartReadingMerge.deduplicated(HeartReadingCodec.decode(old) + some)
                if files.replace(HeartReadingCodec.encode(all), of: day) { days.insert(day) }
            }
            return days
        }
    }

    /// Days that have at least one saved reading.
    func recordedDays() -> Set<DayKey> {
        queue.sync {
            flushLocked()
            return Set(files.sizes().keys)
        }
    }

    /// How big each day's file is. The same size means nothing was added.
    func sizes() -> [DayKey: Int] { queue.sync { files.sizes() } }

    /// Deletes everything (used by UI tests and "erase data").
    func eraseAll() {
        queue.sync {
            pending.removeAll()
            files.eraseAll()
        }
    }

    /// What couldn't be written stays in memory for the next try.
    private func flushLocked() {
        lastFlush = Date()
        guard !pending.isEmpty else { return }
        pending = write(pending)
    }

    /// Returns the readings that aren't on disk.
    private func write(_ readings: [HeartReading]) -> [HeartReading] {
        var left: [HeartReading] = []
        for (day, some) in byDay(readings) where !files.append(HeartReadingCodec.encode(some.sorted { $0.time < $1.time }), to: day) {
            left += some
        }
        return left
    }

    private func byDay(_ readings: [HeartReading]) -> [DayKey: [HeartReading]] {
        Dictionary(grouping: readings) { DayKey($0.time, calendar: calendar) }
    }
}

/// A folder with one file per day ("2026-12-21.bin"). Shared by the heart-rate and the motion store,
/// which each use it from their own queue.
struct DayFiles: Sendable {
    private let folder: URL
    private let fileExtension: String

    init(folderName: String, fileExtension: String) {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(folderName, isDirectory: true)
        self.fileExtension = fileExtension
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Adds bytes at the end. False when they aren't on disk (the phone is full).
    func append(_ bytes: [UInt8], to day: DayKey) -> Bool {
        let url = file(for: day)
        guard FileManager.default.fileExists(atPath: url.path) else { return replace(bytes, of: day) }
        do {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            let end = try handle.seekToEnd()
            do {
                try handle.write(contentsOf: Data(bytes))
            } catch {
                // Half a record would make everything after it unreadable.
                try? handle.truncate(atOffset: end)
                throw error
            }
            return true
        } catch {
            AppLog.error("\(url.lastPathComponent) not saved: \(error.localizedDescription)", "app")
            return false
        }
    }

    /// Writes the whole day at once: the old file stays when that fails.
    @discardableResult
    func replace(_ bytes: [UInt8], of day: DayKey) -> Bool {
        let url = file(for: day)
        do {
            try Data(bytes).write(to: url, options: .atomic)
            return true
        } catch {
            AppLog.error("\(url.lastPathComponent) not saved: \(error.localizedDescription)", "app")
            return false
        }
    }

    /// A day's bytes: empty without a file, nil when the file is there but can't be read.
    func read(_ day: DayKey) -> [UInt8]? {
        let url = file(for: day)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return (try? Data(contentsOf: url)).map { [UInt8]($0) }
    }

    /// Everything from the days between two times, in the order of the files.
    func load<T>(from start: Date, to end: Date, calendar: Calendar, _ decode: ([UInt8]) -> [T]) -> [T] {
        var result: [T] = []
        var day = DayKey(start, calendar: calendar)
        let last = DayKey(end, calendar: calendar)
        while day <= last {
            if let bytes = read(day) { result += decode(bytes) }
            day = day.adding(days: 1, calendar: calendar)
        }
        return result
    }

    /// Every day with a file, and how many bytes it has.
    func sizes() -> [DayKey: Int] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        var result: [DayKey: Int] = [:]
        for url in urls where url.pathExtension == fileExtension {
            let parts = url.deletingPathExtension().lastPathComponent.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { continue }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
            result[DayKey(year: parts[0], month: parts[1], day: parts[2])] = size ?? 0
        }
        return result
    }

    func eraseAll() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func file(for day: DayKey) -> URL {
        folder.appendingPathComponent("\(day).\(fileExtension)")
    }
}
