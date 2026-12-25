import Foundation
import UmbraKit

/// Writes every raw packet to day files in Documents/Raw band data (visible in the Files app:
/// On My iPhone → Umbra).
///
/// Space: the band sends a lot (a full day of stored history is ~9 MB as plain bytes). So the open
/// file is sealed and compressed (LZMA, the tightest built-in compressor) every 1 MB, not just at
/// the end of the day. At most ~1 MB is ever uncompressed; the rest shrinks to a fraction.
/// Older days packed with LZFSE are repacked with LZMA once, in the background.
///
/// Nothing here interprets the bytes: that's the point. Later versions can re-read old days
/// with better decoders ("Re-read band data" in Profile → Data and help).
final class RawRecorder: @unchecked Sendable {
    static let folderName = "Raw band data"
    private static let liveExtension = "umbraraw"
    private static let packedExtension = "lzma"
    /// Older versions packed whole days with LZFSE. Still read; repacked to LZMA in the background.
    private static let oldPackedExtension = "lzfse"
    /// The open file is sealed and compressed once it reaches this size.
    static let partBytes = 1_000_000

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
        queue.async {
            self.packFinishedDays()
            self.repackOldDays()
        }
    }

    /// Keeps one packet. Cheap: buffered, written once a minute on a background queue. Every write wakes the phone's storage, and the band sends all day.
    func record(_ channel: RawArchive.Channel, _ bytes: [UInt8], at time: Date = Date()) {
        let encoded = RawArchive.encode(.init(time: time, channel: channel, bytes: bytes))
        queue.async {
            let stem = RawArchive.fileStem(for: time, calendar: self.calendar)
            if stem != self.openStem { self.rollOver(to: stem) }
            self.buffer += encoded
            if self.buffer.count > 65_536 || time.timeIntervalSince(self.lastFlush) > 60 { self.flushLocked() }
        }
    }

    /// Writes what's buffered (call when the app goes to the background). Compressing a full file
    /// takes a while, so the caller doesn't wait for that.
    func flush() {
        queue.sync { writeLocked() }
        queue.async { self.sealIfFull() }
    }

    /// The same without waiting at all.
    func flushSoon() {
        queue.async { self.flushLocked() }
    }

    /// Size of everything kept, in bytes.
    func totalBytes() -> Int64 {
        queue.sync { flushLocked() }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// Reads every day back, one day at a time (oldest first). A day kept in several pieces
    /// (sealed parts plus the open file) is put back together first.
    func forEachDay(_ body: ([RawArchive.Record]) -> Void) {
        queue.sync { flushLocked() }
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { [Self.liveExtension, Self.packedExtension, Self.oldPackedExtension].contains($0.pathExtension) }
        let days = Dictionary(grouping: files) { String($0.lastPathComponent.prefix(10)) }
        for stem in days.keys.sorted() {
            var records: [RawArchive.Record] = []
            for file in days[stem, default: []].sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard let data = Self.read(file) else { continue }
                records += RawArchive.decode([UInt8](data))
            }
            records.sort { $0.time < $1.time }
            body(records)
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

    private static func read(_ file: URL) -> Data? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        switch file.pathExtension {
        case packedExtension: return try? (data as NSData).decompressed(using: .lzma) as Data
        case oldPackedExtension: return try? (data as NSData).decompressed(using: .lzfse) as Data
        default: return data
        }
    }

    private var liveURL: URL? {
        openStem.map { folder.appendingPathComponent("\($0).\(Self.liveExtension)") }
    }

    private func openLive() {
        guard let url = liveURL else { return }
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: Data(RawArchive.header))
        }
        handle = try? FileHandle(forWritingTo: url)
        _ = try? handle?.seekToEnd()
    }

    private func rollOver(to stem: String) {
        flushLocked()
        try? handle?.close()
        handle = nil
        let previous = openStem
        openStem = stem
        openLive()
        if previous != nil { packFinishedDays() }
    }

    private func flushLocked() {
        writeLocked()
        sealIfFull()
    }

    private func writeLocked() {
        lastFlush = Date()
        guard !buffer.isEmpty else { return }
        // The file couldn't be opened earlier: try again, or the buffer grows forever.
        if handle == nil { openLive() }
        guard let handle else { return }
        try? handle.write(contentsOf: Data(buffer))
        buffer.removeAll(keepingCapacity: true)
    }

    private func sealIfFull() {
        if let size = try? handle?.offset(), size >= UInt64(Self.partBytes) { sealOpenPart() }
    }

    /// Compresses the open file into a numbered part of today and starts a fresh one.
    private func sealOpenPart() {
        guard let url = liveURL, let stem = openStem else { return }
        try? handle?.close()
        handle = nil
        if pack(url, as: stem) == nil {
            // Couldn't compress: keep writing to the same file rather than lose anything.
            openLive()
            return
        }
        openLive()
    }

    /// Writes `file` compressed next to it (never overwriting) and removes the original once the
    /// packed copy is safely written. Returns the packed file.
    @discardableResult
    private func pack(_ file: URL, as stem: String) -> URL? {
        guard let data = try? Data(contentsOf: file),
              let packed = try? (data as NSData).compressed(using: .lzma) as Data else { return nil }
        let target = freeName(stem: stem)
        do {
            try packed.write(to: target, options: .atomic)
            try FileManager.default.removeItem(at: file)
            return target
        } catch {
            AppLog.error("Couldn't pack raw data \(stem): \(error.localizedDescription)", "band")
            return nil
        }
    }

    /// "2026-12-21.umbraraw.lzma", then "2026-12-21-2.umbraraw.lzma", … (sorted in the order written).
    private func freeName(stem: String) -> URL {
        var target = folder.appendingPathComponent("\(stem).\(Self.liveExtension).\(Self.packedExtension)")
        var copy = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent(String(format: "%@-%03d.%@.%@", stem, copy, Self.liveExtension, Self.packedExtension))
            copy += 1
        }
        return target
    }

    /// Compresses every day file except today's.
    private func packFinishedDays() {
        let today = RawArchive.fileStem(for: Date(), calendar: calendar)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == Self.liveExtension {
            let stem = String(file.lastPathComponent.prefix(10))
            guard stem < today, stem != openStem else { continue }
            pack(file, as: stem)
        }
    }

    /// Repacks days an older version compressed with LZFSE: LZMA makes them a good deal smaller.
    private func repackOldDays() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == Self.oldPackedExtension {
            let stem = String(file.lastPathComponent.prefix(10))
            guard let data = Self.read(file),
                  let packed = try? (data as NSData).compressed(using: .lzma) as Data else { continue }
            do {
                try packed.write(to: freeName(stem: stem), options: .atomic)
                try FileManager.default.removeItem(at: file)
            } catch {
                AppLog.error("Couldn't repack raw day \(stem): \(error.localizedDescription)", "band")
            }
        }
    }
}
