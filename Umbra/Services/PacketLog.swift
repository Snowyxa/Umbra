import Foundation
import Observation

/// The recent packets as hex, for debugging: the last 300 lines on screen and a small file to
/// export. The complete record of every byte is the raw archive (Raw band data), compressed, so
/// this file stays small (at most ~4 MB) and is written off the main thread, in batches.
@MainActor
@Observable
final class PacketLog {
    private(set) var recentLines: [String] = []
    private let maximumRecentLines = 300
    private let fileURL: URL
    @ObservationIgnored private let timestampFormatter: ISO8601DateFormatter
    @ObservationIgnored private let writer: LogWriter

    /// Past this the old half moves aside (one old file is kept).
    static let maximumFileBytes = 2_000_000

    init(fileName: String = "umbra-packets.log") {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documents.appendingPathComponent(fileName)
        timestampFormatter = ISO8601DateFormatter()
        timestampFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        writer = LogWriter(url: fileURL, maximumBytes: Self.maximumFileBytes)
    }

    /// The file to share. Everything still waiting is written first.
    var exportURL: URL {
        writer.flush()
        return fileURL
    }

    func record(_ channel: String, _ bytes: [UInt8]) {
        write("\(channel) \(bytes.hexString)")
    }

    func note(_ message: String) {
        write("NOTE \(message)")
    }

    func clear() {
        recentLines.removeAll()
        writer.clear()
    }

    private func write(_ text: String) {
        let line = "\(timestampFormatter.string(from: Date())) \(text)"
        recentLines.append(line)
        if recentLines.count > maximumRecentLines {
            recentLines.removeFirst(recentLines.count - maximumRecentLines)
        }
        writer.append(line + "\n")
    }
}

/// Appends text to a file on a background queue, a batch at a time (never one write per packet).
final class LogWriter: @unchecked Sendable {
    private let url: URL
    private let maximumBytes: Int
    private let queue = DispatchQueue(label: "app.umbra.packetlog", qos: .utility)
    private var buffer = Data()
    private var lastWrite = Date()
    private var scheduled = false

    init(url: URL, maximumBytes: Int) {
        self.url = url
        self.maximumBytes = maximumBytes
    }

    func append(_ text: String) {
        let data = Data(text.utf8)
        queue.async {
            self.buffer.append(data)
            if self.buffer.count > 64_000 {
                self.flushLocked()
            } else if !self.scheduled {
                self.scheduled = true
                self.queue.asyncAfter(deadline: .now() + 60) { self.flushLocked() }
            }
        }
    }

    func flush() {
        queue.sync { flushLocked() }
    }

    func clear() {
        queue.sync {
            buffer.removeAll()
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.appendingPathExtension("old"))
        }
    }

    private func flushLocked() {
        scheduled = false
        guard !buffer.isEmpty else { return }
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int) ?? 0
        if size + buffer.count > maximumBytes {
            let old = url.appendingPathExtension("old")
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.moveItem(at: url, to: old)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: buffer)
            try? handle.close()
        } else {
            try? buffer.write(to: url)
        }
        buffer.removeAll(keepingCapacity: true)
    }
}
