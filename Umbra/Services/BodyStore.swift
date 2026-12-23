import Foundation
import UmbraKit

/// The band's motion and skin temperature, one file per day (see `BodySampleCodec`).
/// Filled from the band's stored history and from "Re-read band data".
final class BodyStore: @unchecked Sendable {
    private let folder: URL
    private let queue = DispatchQueue(label: "app.umbra.body")
    private let calendar: Calendar

    init(calendar: Calendar = .current, folderName: String = "Body") {
        self.calendar = calendar
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Saves right away (history: the band frees its memory after this returns).
    func saveNow(_ samples: [BodySample]) {
        guard !samples.isEmpty else { return }
        queue.sync {
            for (day, daySamples) in Dictionary(grouping: samples, by: { DayKey($0.time, calendar: calendar) }) {
                let url = file(for: day)
                let data = Data(BodySampleCodec.encode(daySamples))
                if let handle = try? FileHandle(forWritingTo: url) {
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                    try? handle.close()
                } else {
                    try? data.write(to: url)
                }
            }
        }
    }

    /// Samples between two times, one per second, oldest first.
    func samples(from start: Date, to end: Date) -> [BodySample] {
        queue.sync {
            var result: [BodySample] = []
            var day = DayKey(start, calendar: calendar)
            let last = DayKey(end, calendar: calendar)
            while day <= last {
                if let data = try? Data(contentsOf: file(for: day)) {
                    result += BodySampleCodec.decode([UInt8](data)).filter { $0.time >= start && $0.time < end }
                }
                day = day.adding(days: 1, calendar: calendar)
            }
            return BodySampleCodec.deduplicated(result)
        }
    }

    /// How big a day's file is. Files only grow, so the same size means nothing was added.
    func bytes(on day: DayKey) -> Int {
        queue.sync { ((try? FileManager.default.attributesOfItem(atPath: file(for: day).path))?[.size] as? Int) ?? 0 }
    }

    func eraseAll() {
        queue.sync {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    private func file(for day: DayKey) -> URL {
        folder.appendingPathComponent("\(day).body")
    }
}
