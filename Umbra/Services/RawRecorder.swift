import Foundation
import UmbraKit

/// Writes every raw packet to day files in Documents/Raw band data (visible in the Files app:
/// On My iPhone → Umbra). Finished days are compressed (LZFSE) to save space.
///
/// Nothing here interprets the bytes: that's the point. Later versions can re-read old days
/// with better decoders ("Re-read band data" in Profile → Data and help).
final class RawRecorder: @unchecked Sendable {
    static let folderName = "Raw band data"
    private static let liveExtension = "umbraraw"
    private static let packedExtension = "lzfse"

    private let queue = DispatchQueue(label: "app.umbra.raw", qos: .utility)
    private let calendar: Calendar
    let folder: URL
    private var handle: FileHandle?
    private var openStem: String?
    private var buffer: [UInt8] = []
    private var lastFlush = Date()

    init(calendar: Calendar = .current, folderName: String = RawRecorder.folderName) {
        self.calendar = calendar
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        folder = documents.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        queue.async { self.packFinishedDays() }
    }

    /// Keeps one packet. Cheap: buffered, written every few seconds on a background queue.
    func record(_ channel: RawArchive.Channel, _ bytes: [UInt8], at time: Date = Date()) {
        let encoded = RawArchive.encode(.init(time: time, channel: channel, bytes: bytes))
        queue.async {
            let stem = RawArchive.fileStem(for: time, calendar: self.calendar)
            if stem != self.openStem { self.rollOver(to: stem) }
            self.buffer += encoded
            if self.buffer.count > 16_384 || time.timeIntervalSince(self.lastFlush) > 5 { self.flushLocked() }
        }
    }

    /// Writes what's buffered (call when the app goes to the background).
    func flush() {
        queue.sync { flushLocked() }
    }

    /// Size of everything kept, in bytes.
    func totalBytes() -> Int64 {
        queue.sync { flushLocked() }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// Reads every day file back, one day at a time (oldest first).
    func forEachDay(_ body: ([RawArchive.Record]) -> Void) {
        queue.sync { flushLocked() }
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { [Self.liveExtension, Self.packedExtension].contains($0.pathExtension) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in files {
            guard var data = try? Data(contentsOf: file) else { continue }
            if file.pathExtension == Self.packedExtension {
                guard let unpacked = try? (data as NSData).decompressed(using: .lzfse) as Data else { continue }
                data = unpacked
            }
            body(RawArchive.decode([UInt8](data)))
        }
    }

    /// Deletes all raw data (fresh start).
    func eraseAll() {
        queue.sync {
            try? handle?.close()
            handle = nil
            openStem = nil
            buffer.removeAll()
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    // MARK: - On the queue

    private func rollOver(to stem: String) {
        flushLocked()
        try? handle?.close()
        handle = nil
        let previous = openStem
        openStem = stem
        let url = folder.appendingPathComponent("\(stem).\(Self.liveExtension)")
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: Data(RawArchive.header))
        }
        handle = try? FileHandle(forWritingTo: url)
        _ = try? handle?.seekToEnd()
        if previous != nil { packFinishedDays() }
    }

    private func flushLocked() {
        lastFlush = Date()
        guard !buffer.isEmpty, let handle else { return }
        try? handle.write(contentsOf: Data(buffer))
        buffer.removeAll(keepingCapacity: true)
    }

    /// Compresses every day file except today's. The original is only removed once the packed copy is written.
    private func packFinishedDays() {
        let today = RawArchive.fileStem(for: Date(), calendar: calendar)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == Self.liveExtension {
            let stem = file.deletingPathExtension().lastPathComponent
            guard stem < today, stem != openStem, let data = try? Data(contentsOf: file),
                  let packed = try? (data as NSData).compressed(using: .lzfse) as Data else { continue }
            // Never overwrite: a day written again later (time-zone change) gets its own packed file.
            var target = folder.appendingPathComponent("\(stem).\(Self.liveExtension).\(Self.packedExtension)")
            var copy = 2
            while FileManager.default.fileExists(atPath: target.path) {
                target = folder.appendingPathComponent("\(stem)-\(copy).\(Self.liveExtension).\(Self.packedExtension)")
                copy += 1
            }
            do {
                try packed.write(to: target, options: .atomic)
                try FileManager.default.removeItem(at: file)
            } catch {
                AppLog.error("Couldn't pack raw day \(stem): \(error.localizedDescription)", "band")
            }
        }
    }
}
