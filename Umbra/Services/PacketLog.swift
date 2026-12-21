import Foundation
import Observation

/// Keeps every raw packet as hex. This is the main tool for working out
/// what unknown bytes mean: export the file and study it.
@MainActor
@Observable
final class PacketLog {
    private(set) var recentLines: [String] = []
    private let maximumRecentLines = 300
    private let fileURL: URL
    private let timestampFormatter: ISO8601DateFormatter
    @ObservationIgnored private var writes = 0

    init(fileName: String = "umbra-packets.log") {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = documents.appendingPathComponent(fileName)
        timestampFormatter = ISO8601DateFormatter()
        timestampFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    var exportURL: URL { fileURL }

    func record(_ channel: String, _ bytes: [UInt8]) {
        write("\(channel) \(bytes.hexString)")
    }

    func note(_ message: String) {
        write("NOTE \(message)")
    }

    func clear() {
        recentLines.removeAll()
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func write(_ text: String) {
        let line = "\(timestampFormatter.string(from: Date())) \(text)"
        recentLines.append(line)
        if recentLines.count > maximumRecentLines {
            recentLines.removeFirst(recentLines.count - maximumRecentLines)
        }
        guard let data = (line + "\n").data(using: .utf8) else { return }
        // This is a debugging log (the full record is the raw archive), so keep it small:
        // past 20 MB the old part moves aside and a new file starts.
        writes += 1
        if writes % 500 == 0,
           let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size]) as? Int, size > 20_000_000 {
            let old = fileURL.appendingPathExtension("old")
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.moveItem(at: fileURL, to: old)
        }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: fileURL)
        }
    }
}
