import Foundation
import UmbraKit

/// The band's motion and skin temperature, one file per day (see `BodySampleCodec`).
/// Filled from the band's stored history and from "Re-read band data".
final class BodyStore: @unchecked Sendable {
    private let files: DayFiles
    private let queue = DispatchQueue(label: "app.umbra.body")
    private let calendar: Calendar

    init(calendar: Calendar = .current, folderName: String = "Body") {
        self.calendar = calendar
        files = DayFiles(folderName: folderName, fileExtension: "body")
    }

    /// Saves right away. False when it isn't all on disk: then the band may not free its memory.
    func saveNow(_ samples: [BodySample]) -> Bool {
        queue.sync {
            for (day, some) in byDay(samples) where !files.append(BodySampleCodec.encode(some), to: day) { return false }
            return true
        }
    }

    /// Adds samples from the raw data, keeping one per second, so re-reading never makes the files grow twice.
    func merge(_ samples: [BodySample]) {
        queue.sync {
            for (day, some) in byDay(samples) {
                guard let old = files.read(day) else { continue }
                files.replace(BodySampleCodec.encode(BodySampleCodec.deduplicated(BodySampleCodec.decode(old) + some)), of: day)
            }
        }
    }

    /// Samples between two times, one per second, oldest first.
    func samples(from start: Date, to end: Date) -> [BodySample] {
        queue.sync {
            BodySampleCodec.deduplicated(files.load(from: start, to: end, calendar: calendar) { bytes in
                BodySampleCodec.decode(bytes).filter { $0.time >= start && $0.time < end }
            })
        }
    }

    /// How big each day's file is. The same size means nothing was added.
    func sizes() -> [DayKey: Int] { queue.sync { files.sizes() } }

    func eraseAll() { queue.sync { files.eraseAll() } }

    private func byDay(_ samples: [BodySample]) -> [DayKey: [BodySample]] {
        Dictionary(grouping: samples) { DayKey($0.time, calendar: calendar) }
    }
}
