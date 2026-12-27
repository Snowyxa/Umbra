import Darwin
import Foundation
import UmbraKit

/// Measures what Umbra asks of your iPhone (`PhoneLog`). Measuring itself costs next to nothing: it reads two
/// counters iOS keeps anyway, when Umbra opens or closes, after a download, and once a minute while it's open.
@MainActor
final class PhoneMeter {
    private(set) var log: PhoneLog
    /// Set by the app: whether the Coach's AI is in memory, and the bytes that came from the band.
    var aiIsAwake: () -> Bool = { false }
    var bytesReceived: () -> Int = { 0 }
    private var isOpen = false
    private var ticking: Task<Void, Never>?

    private static let key = "umbra.phoneLog"

    init() {
        log = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(PhoneLog.self, from: $0) } ?? PhoneLog()
        log.launched(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
    }

    func opened() {
        isOpen = true
        measure()
        ticking?.cancel()
        ticking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60), tolerance: .seconds(10))
                guard !Task.isCancelled else { return }
                self?.measure()
            }
        }
    }

    func closed() {
        ticking?.cancel()
        isOpen = false
        measure()
        save()
    }

    func downloaded(seconds: TimeInterval, whileListening: Bool) {
        log.downloaded(seconds: seconds, whileListening: whileListening, at: Date(), calendar: .current)
        measure()
        save()
    }

    /// Also called right before and after the AI wakes up or goes, so its minutes are right.
    func measure() {
        log.measure(.init(work: Self.processorSeconds, bytes: bytesReceived(), memory: Self.memory),
                    isOpen: isOpen, aiIsAwake: aiIsAwake(), at: Date(), calendar: .current)
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(log), forKey: Self.key)
    }

    // MARK: - What iOS keeps track of

    /// Processor time of Umbra since it started, all cores together.
    private static var processorSeconds: TimeInterval {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return 0 }
        func seconds(_ time: timeval) -> TimeInterval { TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    /// Memory in MB, the way iOS counts it when it decides which apps have to go.
    static var memory: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
