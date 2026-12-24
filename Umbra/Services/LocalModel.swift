import Foundation
import os
import Observation
// The UI tests build without the AI engine (project-uitests.yml): it takes most of the build time and
// no UI test uses it. The app you install always has it; see "check the AI engine is in" in CI.
#if canImport(MLXLLM)
import HuggingFace
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers
#endif

/// Umbra's own AI: an open-weight model (Qwen 3, Apache-2.0) that runs on the iPhone with MLX.
/// Qwen 3 replaced Qwen 3.5 (Dec 18 2026): Qwen 3.5's newer design crashed while answering
/// in the MLX version we can build with; Qwen 3 is the proven, well-supported one.
/// It's downloaded once, only after the user says yes, and kept in Application Support so iOS
/// doesn't clear it. Nothing is sent anywhere when it runs.
@MainActor
@Observable
final class LocalModel {
    enum State: Equatable {
        case notInstalled
        case downloading(Double)
        case loading
        case ready
        case failed(String)
    }

    /// Two sizes of the same open model. Smarter needs an iPhone with 8 GB of memory.
    enum Variant: String, CaseIterable, Identifiable {
        case standard, smarter
        var id: String { rawValue }
        var repo: String { self == .standard ? "mlx-community/Qwen3-1.7B-4bit" : "mlx-community/Qwen3-4B-4bit" }
        /// The folder name the download lands in, used to check it's on disk.
        var folderName: String { "models--" + repo.replacingOccurrences(of: "/", with: "--") }
        var displayName: String { self == .standard ? "Qwen 3 1.7B" : "Qwen 3 4B" }
        var title: String { self == .standard ? "Standard" : "Smarter" }
        var downloadSize: String { self == .standard ? "1.0 GB" : "2.3 GB" }
        /// How smart it is, out of `mostSmart`: the dots next to its name.
        var smartness: Int { self == .standard ? 1 : 2 }
        static let mostSmart = 2
        var summary: String { self == .standard ? "Faster, simpler answers" : "Better answers, slower" }
        /// Free memory needed to run it: the weights plus room to read a question and answer it.
        var neededBytes: UInt64 { self == .standard ? 1_500_000_000 : 2_900_000_000 }
        /// Memory for each token it reads or writes: layers x 2 (keys, values) x 8 heads x 128 numbers x 2 bytes.
        var bytesPerToken: Int { (self == .standard ? 28 : 36) * 2 * 8 * 128 * 2 }
    }

    private static let variantKey = "umbra.localModel.variant"
    private static let installedKey = "umbra.localModel.installed"

    /// The model in use (or about to be downloaded).
    private(set) var variant: Variant = Variant(rawValue: UserDefaults.standard.string(forKey: "umbra.localModel.variant") ?? "") ?? .standard

    /// Smarter is offered on iPhones with about 8 GB of memory or more.
    static var canRunSmarter: Bool { ProcessInfo.processInfo.physicalMemory >= 7_400_000_000 }

    static var displayName: String { Variant(rawValue: UserDefaults.standard.string(forKey: variantKey) ?? "")?.displayName ?? Variant.standard.displayName }
    static var downloadSize: String { Variant(rawValue: UserDefaults.standard.string(forKey: variantKey) ?? "")?.downloadSize ?? Variant.standard.downloadSize }

    #if canImport(MLXLLM)
    private var configuration: ModelConfiguration {
        ModelConfiguration(id: variant.repo, extraEOSTokens: ["<|im_end|>"])
    }
    @ObservationIgnored private(set) var container: ModelContainer?
    #endif

    /// Picks which model to download next. Removes the other one first if it's on the phone.
    func choose(_ newVariant: Variant) {
        guard newVariant != variant else { return }
        if isInstalled || state != .notInstalled { remove() }
        variant = newVariant
        UserDefaults.standard.set(newVariant.rawValue, forKey: Self.variantKey)
    }

    private(set) var state: State = .notInstalled
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Installed means: we finished a download AND this model's weights are still on disk.
    var isInstalled: Bool { UserDefaults.standard.bool(forKey: Self.installedKey) && weightsOnDisk }

    /// True when a .safetensors file of the chosen model is still in the Models folder.
    var weightsOnDisk: Bool {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Models", isDirectory: true)
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return false }
        for case let url as URL in files where url.pathExtension == "safetensors" && url.path.contains(variant.folderName) {
            return true
        }
        return false
    }

    /// Deletes downloads of models Umbra no longer uses (the old Qwen 3.5), freeing their space.
    private static func removeOldModels() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Models", isDirectory: true)
        let current = Variant.allCases.map(\.folderName)
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return }
        // HubCache keeps each model in a "models--owner--name" folder (sometimes one level down).
        func sweep(_ folder: URL, names: [String]) {
            for name in names where name.hasPrefix("models--") && !current.contains(name) {
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
                AppLog.info("Removed old model \(name)", "ai")
            }
        }
        sweep(root, names: items)
        for item in items where !item.hasPrefix("models--") {
            let sub = root.appendingPathComponent(item)
            if let inner = try? FileManager.default.contentsOfDirectory(atPath: sub.path) { sweep(sub, names: inner) }
        }
    }

    /// Checks the disk again, so the screens notice right away when the model is gone.
    func refresh() {
        guard task == nil else { return }
        if !isInstalled, state != .notInstalled {
            dropContainer()
            state = .notInstalled
        }
        if !weightsOnDisk { UserDefaults.standard.set(false, forKey: Self.installedKey) }
    }
    var isReady: Bool { state == .ready }

    /// Where the weights live: Application Support, which iOS never clears on its own.
    static var folder: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var marked = url
        try? marked.setResourceValues(values)
        return url
    }

    init(isUITesting: Bool) {
        guard !isUITesting else { return }
        Self.removeOldModels()
        if !weightsOnDisk { UserDefaults.standard.set(false, forKey: Self.installedKey) }
    }

    /// Downloads (first time) and loads the model. Safe to call again; it does nothing while busy.
    func install() {
        guard task == nil, state != .ready else { return }
        state = isInstalled ? .loading : .downloading(0)
        task = Task { [weak self] in
            await self?.load()
            self?.task = nil
        }
    }

    /// Loads an installed model in the background (at launch or when the Companion opens).
    func loadIfInstalled() {
        guard isInstalled, state == .notInstalled || isFailed else { return }
        install()
    }

    private var isFailed: Bool {
        if case .failed = state { return true }
        return false
    }

    #if canImport(MLXLLM)
    private func dropContainer() { container = nil }

    private func load() async {
        // Don't start something iOS would close the app for.
        let free = UInt64(os_proc_available_memory())
        AppLog.info("Loading \(variant.displayName) (installed: \(isInstalled)), free memory \(AppLog.freeMemory)", "ai")
        if free > 0, free < variant.neededBytes {
            let gb = { (bytes: UInt64) in String(format: "%.1f GB", Double(bytes) / 1_000_000_000) }
            state = .failed("iOS gives Umbra \(gb(free)) of memory right now; the \(variant.title) model needs about \(gb(variant.neededBytes)). \(variant == .smarter ? "Tap its name at the top and pick Standard, or close some apps." : "Close some apps and try again.")")
            AppLog.error("Not enough memory to load: \(gb(free)) free", "ai")
            return
        }
        // Keep MLX's spare-buffer cache small, so memory goes back to iOS instead of piling up.
        Memory.cacheLimit = 32 * 1024 * 1024
        AppLog.busy("loading \(variant.displayName)")
        defer { AppLog.notBusy() }
        do {
            let hub = HubClient(cache: HubCache(cacheDirectory: Self.folder))
            // withError turns MLX errors into Swift errors instead of closing the app.
            let loaded = try await withError { try await loadModelContainer(
                from: #hubDownloader(hub),
                using: #huggingFaceTokenizerLoader(),
                configuration: configuration,
                progressHandler: { [weak self] value in
                    let fraction = value.fractionCompleted
                    Task { @MainActor in
                        guard let self, case .downloading = self.state else { return }
                        // At 100% the weights are being read into memory.
                        self.state = fraction >= 0.999 ? .loading : .downloading(fraction)
                    }
                }
            ) }
            container = loaded
            AppLog.info("\(variant.displayName) ready, free memory \(AppLog.freeMemory)", "ai")
            UserDefaults.standard.set(true, forKey: Self.installedKey)
            state = .ready
        } catch is CancellationError {
            state = .notInstalled
        } catch let error as MLXError {
            AppLog.error("Loading failed: \(error.localizedDescription)", "ai")
            state = .failed("Umbra AI couldn't start. Export the error log in Profile and send it over.")
        } catch {
            AppLog.error("Download or load failed: \(error)", "ai")
            state = .failed("Download failed. Check your Wi-Fi and try again.")
        }
    }

    private func clearMemory() { Memory.clearCache() }
    #else
    private func dropContainer() {}
    private func clearMemory() {}
    private func load() async { state = .failed("This test build has no AI engine.") }
    #endif

    /// Frees the memory (the model stays downloaded).
    func unload() {
        // A download keeps going; only loading into memory is stopped.
        if state == .loading, isInstalled {
            task?.cancel()
            task = nil
        }
        dropContainer()
        clearMemory()
        if state == .ready || (state == .loading && isInstalled) { state = .notInstalled }
    }

    /// Loads the model if it's downloaded but asleep, and waits (up to 60 s) until it's ready.
    func ensureLoaded() async -> Bool {
        if isReady { return true }
        guard isInstalled else { return false }
        install()
        for _ in 0..<300 where state == .loading || task != nil {
            try? await Task.sleep(for: .milliseconds(200))
        }
        return isReady
    }

    /// Deletes the download.
    func remove() {
        task?.cancel()
        task = nil
        dropContainer()
        try? FileManager.default.removeItem(at: Self.folder)
        UserDefaults.standard.set(false, forKey: Self.installedKey)
        state = .notInstalled
    }
}
