import Foundation
import os
import Observation
import HuggingFace
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

/// Umbra's own AI: an open-weight model (Qwen 3.5, 2B, Apache-2.0) that runs on the iPhone with MLX.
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
        var repo: String { self == .standard ? "mlx-community/Qwen3.5-2B-4bit" : "mlx-community/Qwen3.5-4B-4bit" }
        var displayName: String { self == .standard ? "Qwen 3.5 2B" : "Qwen 3.5 4B" }
        var title: String { self == .standard ? "Standard" : "Smarter" }
        var downloadSize: String { self == .standard ? "1.75 GB" : "3.0 GB" }
        /// Free memory needed while it runs.
        /// Free memory needed to run it: the weights plus a little room to think.
        var neededBytes: UInt64 { self == .standard ? 1_900_000_000 : 2_900_000_000 }
    }

    private static let variantKey = "umbra.localModel.variant"
    private static let installedKey = "umbra.localModel.installed"

    /// The model in use (or about to be downloaded).
    private(set) var variant: Variant = Variant(rawValue: UserDefaults.standard.string(forKey: "umbra.localModel.variant") ?? "") ?? .standard

    /// Smarter is offered on iPhones with about 8 GB of memory or more.
    static var canRunSmarter: Bool { ProcessInfo.processInfo.physicalMemory >= 7_400_000_000 }

    static var displayName: String { Variant(rawValue: UserDefaults.standard.string(forKey: variantKey) ?? "")?.displayName ?? Variant.standard.displayName }
    static var downloadSize: String { Variant(rawValue: UserDefaults.standard.string(forKey: variantKey) ?? "")?.downloadSize ?? Variant.standard.downloadSize }

    private var configuration: ModelConfiguration {
        ModelConfiguration(id: variant.repo, extraEOSTokens: ["<|im_end|>"])
    }

    /// Picks which model to download next. Removes the other one first if it's on the phone.
    func choose(_ newVariant: Variant) {
        guard newVariant != variant else { return }
        if isInstalled || state != .notInstalled { remove() }
        variant = newVariant
        UserDefaults.standard.set(newVariant.rawValue, forKey: Self.variantKey)
    }

    private(set) var state: State = .notInstalled
    @ObservationIgnored private(set) var container: ModelContainer?
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Installed means: we finished a download AND the weights are still on disk.
    var isInstalled: Bool { UserDefaults.standard.bool(forKey: Self.installedKey) && Self.weightsOnDisk }

    /// True when a .safetensors file is still in the Models folder.
    static var weightsOnDisk: Bool {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Models", isDirectory: true)
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return false }
        for case let url as URL in files where url.pathExtension == "safetensors" { return true }
        return false
    }

    /// Checks the disk again, so the screens notice right away when the model is gone.
    func refresh() {
        guard task == nil else { return }
        if !isInstalled, state != .notInstalled {
            container = nil
            state = .notInstalled
        }
        if !Self.weightsOnDisk { UserDefaults.standard.set(false, forKey: Self.installedKey) }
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

    private func load() async {
        // Don't start something iOS would close the app for.
        let free = UInt64(os_proc_available_memory())
        if free > 0, free < variant.neededBytes {
            let gb = { (bytes: UInt64) in String(format: "%.1f GB", Double(bytes) / 1_000_000_000) }
            state = .failed("iOS gives Umbra \(gb(free)) of memory right now; the \(variant.title) model needs about \(gb(variant.neededBytes)).")
            return
        }
        do {
            let hub = HubClient(cache: HubCache(cacheDirectory: Self.folder))
            let loaded = try await loadModelContainer(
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
            )
            container = loaded
            UserDefaults.standard.set(true, forKey: Self.installedKey)
            state = .ready
        } catch is CancellationError {
            state = .notInstalled
        } catch {
            state = .failed("Download failed. Check your Wi-Fi and try again.")
        }
    }

    /// Frees the memory (the model stays downloaded).
    func unload() {
        // A download keeps going; only loading into memory is stopped.
        if state == .loading, isInstalled {
            task?.cancel()
            task = nil
        }
        container = nil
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
        container = nil
        try? FileManager.default.removeItem(at: Self.folder)
        UserDefaults.standard.set(false, forKey: Self.installedKey)
        state = .notInstalled
    }
}
