import Foundation
import MetricKit
import os

/// Umbra's own log, so problems can be found after the fact.
///
/// Big picture, four ways something lands in the log file:
/// 1. `AppLog.info / .error`: what the app is doing (model loading, answers, the band).
/// 2. Crashes: a signal handler writes the crash and a backtrace before the app dies.
///    Swift and MLX error messages go to stderr, which is pointed at the same file.
/// 3. "Busy" markers: written before risky work (the AI answering). If the app is gone and the
///    marker is still there at the next launch, iOS killed it, usually for using too much memory.
/// 4. Apple's own crash reports (MetricKit), delivered at the next launch.
///
/// Profile → Troubleshooting → Export error log shares it all as one text file.
enum AppLog {
    private static let queue = DispatchQueue(label: "umbra.log")
    private static let logger = Logger(subsystem: "app.umbra.personal", category: "app")
    private static var started = false
    /// The busy marker while the Coach answers.
    static let answering = "Umbra AI answering a message"
    /// True when Umbra closed in the middle of an answer last time.
    private(set) static var closedWhileAnswering = false

    static var folder: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    static var fileURL: URL { folder.appendingPathComponent("umbra.log") }
    private static var busyURL: URL { folder.appendingPathComponent("busy.txt") }
    private static var openURL: URL { folder.appendingPathComponent("open.txt") }

    /// Call once, as early as possible at launch.
    static func start() {
        guard !started else { return }
        started = true
        trimIfLarge()
        crashFD = open(fileURL.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        let isTesting = ProcessInfo.processInfo.arguments.contains("-UITests")
        // Swift fatalError and MLX errors print to stderr: keep them in the file too.
        if crashFD >= 0, !isTesting { dup2(crashFD, STDERR_FILENO) }
        installCrashHandlers()
        MetricReports.shared.start()

        let info = Bundle.main.infoDictionary
        write("──────── Launch · Umbra \(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?")) · iOS \(osVersion) · \(deviceModel) · free memory \(freeMemory) ────────")

        if let busy = try? String(contentsOf: busyURL, encoding: .utf8) {
            write("⚠️ LAST TIME UMBRA CLOSED WHILE: \(busy). No crash was caught, so iOS most likely stopped it (usually for using too much memory).")
            closedWhileAnswering = busy.hasPrefix(answering)
            try? FileManager.default.removeItem(at: busyURL)
        } else if let open = try? String(contentsOf: openURL, encoding: .utf8) {
            write("⚠️ Last time Umbra closed while it was open on screen (since \(open)).")
        }
        // The band can start Umbra in the background: only `cameToFront` says it's on screen.
        markOpen(false)
    }

    // MARK: Writing

    static func info(_ message: String, _ area: String = "app") {
        logger.info("[\(area, privacy: .public)] \(message, privacy: .public)")
        write("[\(area)] \(message)")
    }

    static func error(_ message: String, _ area: String = "app") {
        logger.error("[\(area, privacy: .public)] \(message, privacy: .public)")
        write("❌ [\(area)] \(message)")
    }

    private static func write(_ line: String) {
        if !started { start() }
        let stamp = stampFormatter.string(from: Date())
        let text = "\(stamp) \(line)\n"
        queue.async {
            guard crashFD >= 0 else { return }
            text.utf8CString.withUnsafeBufferPointer { buffer in
                _ = Darwin.write(crashFD, buffer.baseAddress, buffer.count - 1)
            }
        }
    }

    /// Waits until everything queued is on disk.
    static func flush() { queue.sync {} }

    // MARK: Busy markers

    /// Marks risky work. If the app dies before `notBusy()`, the next launch reports it.
    static func busy(_ what: String) {
        let text = "\(what) · started \(Date().formatted(date: .omitted, time: .standard)) · free memory then \(freeMemory)"
        try? text.write(to: busyURL, atomically: true, encoding: .utf8)
    }

    static func notBusy() {
        try? FileManager.default.removeItem(at: busyURL)
    }

    /// While the app is on screen a marker exists; it's removed when Umbra goes to the background.
    static func markOpen(_ open: Bool) {
        if open {
            try? Date().formatted(date: .omitted, time: .standard).write(to: openURL, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: openURL)
        }
    }

    // MARK: Export

    /// One text file with the device details, the log and Apple's crash reports.
    static func exportFile(extra: String) -> URL {
        flush()
        var text = """
        UMBRA ERROR LOG
        Made: \(Date().formatted(date: .abbreviated, time: .standard))
        Device: \(deviceModel) · iOS \(osVersion)
        Memory: \(String(format: "%.1f GB", Double(ProcessInfo.processInfo.physicalMemory) / 1e9)) total, \(freeMemory) free for Umbra
        \(extra)

        ===== LOG =====

        """
        // A trimmed file can start halfway a character: read it anyway.
        text += (try? Data(contentsOf: fileURL)).map { String(decoding: $0, as: UTF8.self) } ?? "(empty)"
        let reports = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for report in reports.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).suffix(5) {
            text += "\n\n===== APPLE REPORT \(report.lastPathComponent) =====\n"
            text += (try? String(contentsOf: report, encoding: .utf8)) ?? ""
        }
        let name = "Umbra log \(Date().formatted(.iso8601.year().month().day())).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func clear() {
        queue.sync {
            if crashFD >= 0 { ftruncate(crashFD, 0) }
        }
        let reports = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        reports.filter { $0.pathExtension == "json" }.forEach { try? FileManager.default.removeItem(at: $0) }
        info("Log cleared")
    }

    // MARK: Helpers

    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()

    static var osVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    static var freeMemory: String {
        let bytes = os_proc_available_memory()
        return bytes == 0 ? "unknown" : String(format: "%.2f GB", Double(bytes) / 1e9)
    }

    static var deviceModel: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Keeps the file small: past 1 MB only the newest half is kept.
    private static func trimIfLarge() {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.size] as? Int,
              size > 1_000_000, let data = try? Data(contentsOf: fileURL) else { return }
        try? data.suffix(500_000).write(to: fileURL)
    }

    private static func installCrashHandlers() {
        NSSetUncaughtExceptionHandler { exception in
            let text = "💥 CRASH (exception) \(exception.name.rawValue): \(exception.reason ?? "")\n\(exception.callStackSymbols.joined(separator: "\n"))\n"
            text.utf8CString.withUnsafeBufferPointer { buffer in
                _ = Darwin.write(crashFD, buffer.baseAddress, buffer.count - 1)
            }
        }
        for code in [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGFPE] {
            signal(code, crashSignalHandler)
        }
    }
}

// MARK: Crash signals (plain C-style globals: a signal handler can't use Swift objects safely)

private var crashFD: Int32 = -1

private func crashSignalHandler(_ code: Int32) {
    let name: StaticString
    switch code {
    case SIGABRT: name = "\n💥 CRASH: SIGABRT (the app stopped itself: a failed check or fatal error, see the lines above)\n"
    case SIGSEGV: name = "\n💥 CRASH: SIGSEGV (bad memory access)\n"
    case SIGBUS: name = "\n💥 CRASH: SIGBUS (bad memory access)\n"
    case SIGILL: name = "\n💥 CRASH: SIGILL (illegal instruction)\n"
    case SIGTRAP: name = "\n💥 CRASH: SIGTRAP (a Swift runtime check failed, see the lines above)\n"
    default: name = "\n💥 CRASH: signal\n"
    }
    if crashFD >= 0 {
        _ = write(crashFD, name.utf8Start, name.utf8CodeUnitCount)
        var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 64)
        let count = backtrace(&frames, Int32(frames.count))
        backtrace_symbols_fd(&frames, count, crashFD)
    }
    // Let iOS handle the crash as usual (and write its own report).
    signal(code, SIG_DFL)
    raise(code)
}

// MARK: Apple's crash reports

/// Receives Apple's diagnostics (crashes, hangs) at the launch after they happen.
final class MetricReports: NSObject, MXMetricManagerSubscriber {
    static let shared = MetricReports()

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let crashes = payload.crashDiagnostics ?? []
            for crash in crashes {
                AppLog.error("Apple crash report: exception \(crash.exceptionType?.stringValue ?? "?"), signal \(crash.signal?.stringValue ?? "?"), reason: \(crash.terminationReason ?? "?")", "crash")
            }
            let name = "apple-\(Int(payload.timeStampEnd.timeIntervalSince1970)).json"
            try? payload.jsonRepresentation().write(to: AppLog.folder.appendingPathComponent(name))
        }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for payload in payloads {
            guard let exits = payload.applicationExitMetrics?.foregroundExitData else { continue }
            let memory = exits.cumulativeMemoryResourceLimitExitCount
            let crashes = exits.cumulativeAbnormalExitCount + exits.cumulativeBadAccessExitCount + exits.cumulativeIllegalInstructionExitCount
            if memory > 0 || crashes > 0 {
                AppLog.info("Apple daily report: closed by iOS for memory \(memory)×, crashed \(crashes)× while on screen", "crash")
            }
        }
    }
}
