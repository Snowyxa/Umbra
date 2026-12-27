import Foundation
import UmbraKit

/// The band's motion and skin temperature, one file per day (see `BodySampleCodec`). Steps and blood oxygen are in a
/// small file next to it (`BandExtraCodec`).
/// Filled from the band's stored history and from "Re-read band data".
final class BodyStore: @unchecked Sendable {
    private let files: DayFiles
    private let extraFiles: DayFiles
    private let queue = DispatchQueue(label: "app.umbra.body")
    private let calendar: Calendar

    init(calendar: Calendar = .current, folderName: String = "Body") {
        self.calendar = calendar
        files = DayFiles(folderName: folderName, fileExtension: "body")
        extraFiles = DayFiles(folderName: folderName, fileExtension: "extra")
    }

    /// Saves right away. False when it isn't all on disk: then the band may not free its memory.
    func saveNow(_ samples: [BodySample]) -> Bool {
        queue.sync {
            for (day, some) in byDay(samples) {
                let extras = BandExtra.worthKeeping(some.compactMap(\.extra))
                guard files.append(BodySampleCodec.encode(some), to: day),
                      extras.isEmpty || extraFiles.append(BandExtraCodec.encode(extras), to: day) else { return false }
            }
            return true
        }
    }

    /// Adds samples from the raw data, keeping one per second, so re-reading never makes the files grow twice.
    func merge(_ samples: [BodySample]) {
        queue.sync {
            for (day, some) in byDay(samples) {
                guard let old = files.read(day) else { continue }
                files.replace(BodySampleCodec.encode(BodySampleCodec.deduplicated(BodySampleCodec.decode(old) + some)), of: day)
                let extras = some.compactMap(\.extra)
                guard !extras.isEmpty, let known = extraFiles.read(day) else { continue }
                extraFiles.replace(BandExtraCodec.encode(BandExtra.worthKeeping(BandExtraCodec.decode(known) + extras)), of: day)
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

    /// Steps and blood oxygen between two times, one per second, oldest first.
    func extras(from start: Date, to end: Date) -> [BandExtra] {
        queue.sync {
            BandExtra.worthKeeping(extraFiles.load(from: start, to: end, calendar: calendar) { bytes in
                BandExtraCodec.decode(bytes).filter { $0.time >= start && $0.time < end }
            })
        }
    }

    /// The same as `sizes`, for steps and blood oxygen.
    func extraSizes() -> [DayKey: Int] { queue.sync { extraFiles.sizes() } }

    /// How big each day's file is. The same size means nothing was added.
    func sizes() -> [DayKey: Int] { queue.sync { files.sizes() } }

    private func byDay(_ samples: [BodySample]) -> [DayKey: [BodySample]] {
        Dictionary(grouping: samples) { DayKey($0.time, calendar: calendar) }
    }
}
