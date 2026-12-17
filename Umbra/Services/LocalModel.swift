import Foundation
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

    static let displayName = "Qwen 3.5 2B"
    static let downloadSize = "1.75 GB"
    private static let configuration = ModelConfiguration(
        id: "mlx-community/Qwen3.5-2B-4bit",
        extraEOSTokens: ["<|im_end|>"]
    )
    private static let installedKey = "umbra.localModel.installed"
    private static let promptedKey = "umbra.localModel.prompted"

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

    /// The Companion asks once, the first time it opens.
    var shouldPrompt: Bool {
        !isInstalled && !UserDefaults.standard.bool(forKey: Self.promptedKey) && state == .notInstalled
    }

    func markPrompted() { UserDefaults.standard.set(true, forKey: Self.promptedKey) }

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
        if isUITesting {
            UserDefaults.standard.set(!ProcessInfo.processInfo.arguments.contains("-ShowModelPrompt"), forKey: Self.promptedKey)
        }
    }

    /// Downloads (first time) and loads the model. Safe to call again; it does nothing while busy.
    func install() {
        markPrompted()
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
        do {
            let hub = HubClient(cache: HubCache(cacheDirectory: Self.folder))
            let loaded = try await loadModelContainer(
                from: #hubDownloader(hub),
                using: #huggingFaceTokenizerLoader(),
                configuration: Self.configuration,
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
        container = nil
        if state == .ready { state = .notInstalled }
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
