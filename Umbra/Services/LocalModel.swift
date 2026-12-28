import Foundation
import os
import Observation
import UIKit
// The UI tests build without the AI engine (project-uitests.yml): it takes most of the build time and
// no UI test uses it. The app you install always has it; see "check the AI engine is in" in CI.
#if canImport(MLXLLM)
import CryptoKit
import HuggingFace
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXNN
import Tokenizers
#endif

/// Umbra's own AI: an open-weight model (MiniCPM5 or Qwen 3, both Apache-2.0) that runs on the iPhone with MLX.
/// MiniCPM5 2B is the first choice since Dec 27 2026: in a test with the Coach's own work it was as good as Qwen 3 4B
/// at 60% of the size, and it needs less memory for each word. It only knows English and Chinese.
/// Qwen 3 replaced Qwen 3.5 (Dec 18 2026): Qwen 3.5's newer design crashed while answering
/// in the MLX version we can build with; Qwen 3 is the proven, well-supported one.
/// Standard carries extra training for Umbra's Coach on top (Dec 28 2026): a 50 MB file (LoRA), made from made-up chats.
/// The model itself stays as it is, and the app can take the training off again for general questions (`CoachFacts`).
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

    /// `light` and `large` are Qwen 3. The names in quotes are what older versions of Umbra saved.
    enum Variant: String, CaseIterable, Identifiable {
        case light = "standard", mini, large = "smarter"
        var id: String { rawValue }
        /// Large needs an iPhone with about 8 GB of memory.
        static var choices: [Variant] {
            allCases.filter { $0 != .large || ProcessInfo.processInfo.physicalMemory >= 7_400_000_000 }
        }
        private func pick<T>(_ light: T, _ mini: T, _ large: T) -> T {
            switch self {
            case .light: return light
            case .mini: return mini
            case .large: return large
            }
        }
        var repo: String {
            pick("mlx-community/Qwen3-1.7B-4bit", "mlx-community/MiniCPM5-2B-mlx-4Bit", "mlx-community/Qwen3-4B-4bit")
        }
        /// The exact version of the files on Hugging Face, so nobody can swap them for others later.
        /// For Qwen it's the only version there has been since Umbra started, so a phone that already has the model keeps it.
        var revision: String {
            pick("3b1b1768f8f8cf8351c712464f906e86c2b8269e", "86ad5182c5a8532a4681ab972011d34c3b89477a", "4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25")
        }
        /// The folder name the download lands in, used to check it's on disk.
        var folderName: String { "models--" + repo.replacingOccurrences(of: "/", with: "--") }
        var displayName: String { pick("Qwen 3 1.7B", "MiniCPM5 2B", "Qwen 3 4B") }
        var title: String { pick("Light", "Standard", "Large") }
        var downloadSize: String { pick("1.0 GB", "1.5 GB", "2.3 GB") }
        /// How smart it is, out of `mostSmart`: the dots next to its name.
        var smartness: Int { self == .light ? 1 : 2 }
        static let mostSmart = 2
        var summary: String { pick("Smallest, simpler answers", "Best choice. English only", "Slower. Also other languages") }
        /// Free memory needed to run it: the weights plus room to read a question and answer it.
        var neededBytes: UInt64 { pick(1_500_000_000, 1_950_000_000, 2_900_000_000) }
        /// Memory for each token it reads or writes: layers x heads x 2 (keys, values) x 128 numbers x 2 bytes.
        var bytesPerToken: Int { pick(28 * 8, 42 * 2, 36 * 8) * 2 * 128 * 2 }
        var isEnglishOnly: Bool { self == .mini }
        /// It writes its orders in its answer, in a way the AI engine doesn't know (see `CoachToolText`).
        var writesToolsAsText: Bool { self == .mini }
    }

    private static let variantKey = "umbra.localModel.variant"
    private static let installedKey = "umbra.localModel.installed"

    /// The model in use (or about to be downloaded).
    private(set) var variant: Variant = Variant(rawValue: UserDefaults.standard.string(forKey: "umbra.localModel.variant") ?? "")
        // Older versions didn't save a choice for the light one: who has a model without a choice, has that one.
        ?? (UserDefaults.standard.bool(forKey: "umbra.localModel.installed") ? .light : .mini)

    #if canImport(MLXLLM)
    private var configuration: ModelConfiguration {
        ModelConfiguration(id: variant.repo, revision: variant.revision, extraEOSTokens: ["<|im_end|>"],
                           // Else the engine takes MiniCPM for a Llama and looks for orders in every {.
                           toolCallFormat: .json)
    }
    @ObservationIgnored private(set) var container: ModelContainer?
    @ObservationIgnored private var training: LoRAContainer?
    @ObservationIgnored private var trainingIsOn = false
    /// The extra training is on the phone and was put on the loaded model.
    var hasTraining: Bool { training != nil }

    /// Puts the extra training on the model, or takes it off.
    func useTraining(_ on: Bool) async {
        guard let container, let training, on != trainingIsOn else { return }
        trainingIsOn = on
        await container.perform { context in
            if on { try? context.model.load(adapter: training) } else { context.model.unload(adapter: training) }
        }
    }

    /// A release of Umbra's own repository (not a plain file link: GitHub limits those). The checksum makes sure
    /// it's exactly the file that was tested.
    private nonisolated static let trainingURL =
        URL(string: "https://github.com/Snowyxa/Umbra/releases/download/coach-1/adapters.safetensors")!
    private nonisolated static let trainingSHA256 = "4d542f2a0e7eeaeb5e8487f86f46288348c5eb88eefa0b3ce0ea8cc533d49930"

    /// Downloads the training once and puts it on the model. Without internet the model works without it,
    /// and Umbra tries again the next time it loads.
    private func addTraining(to container: ModelContainer) async -> LoRAContainer? {
        guard variant == .mini else { return nil }
        let file = Self.folder.appendingPathComponent("coach-1.safetensors")
        do {
            if !FileManager.default.fileExists(atPath: file.path) { try await Self.downloadTraining(to: file) }
            return try await withError {
                let adapter = LoRAContainer(
                    configuration: LoRAConfiguration(numLayers: 42, loraParameters: .init(rank: 16, scale: 2)),
                    parameters: .unflattened(try MLX.loadArrays(url: file)))
                try await container.perform { context in try context.model.load(adapter: adapter) }
                return adapter
            }
        } catch {
            AppLog.error("The Coach's extra training isn't on: \(error.localizedDescription)", "ai")
            return nil
        }
    }

    private nonisolated static func downloadTraining(to file: URL) async throws {
        let (temporary, response) = try await URLSession.shared.download(for: URLRequest(url: trainingURL, timeoutInterval: 20))
        defer { try? FileManager.default.removeItem(at: temporary) }
        let data = try Data(contentsOf: temporary, options: .mappedIfSafe)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let sum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard status == 200, sum == trainingSHA256 else {
            AppLog.error("The training download is wrong: HTTP \(status), \(data.count) bytes, \(sum.prefix(8))", "ai")
            throw URLError(.badServerResponse)
        }
        try FileManager.default.moveItem(at: temporary, to: file)
    }
    #else
    var hasTraining: Bool { false }
    func useTraining(_ on: Bool) async {}
    #endif

    /// Picks which model to download next. Removes the other one first if it's on the phone.
    func choose(_ newVariant: Variant) {
        guard newVariant != variant else { return }
        if isInstalled || state != .notInstalled { remove() }
        variant = newVariant
        UserDefaults.standard.set(newVariant.rawValue, forKey: Self.variantKey)
    }

    private(set) var state: State = .notInstalled {
        didSet { if (oldValue == .loading || oldValue == .ready) != isInMemory { onMemoryChange?() } }
    }
    /// The model takes up memory now, or is on its way in.
    var isInMemory: Bool { state == .loading || state == .ready }
    /// Called when that changes, so its minutes can be counted.
    @ObservationIgnored var onMemoryChange: (() -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// A load that was stopped while the weights went into memory. It can't stop halfway, so the next one waits for it.
    @ObservationIgnored private var stopped: Task<Void, Never>?
    /// A question is being answered. When it isn't, the model has no reason to stay in memory.
    @ObservationIgnored var isAnswering = false

    /// Installed means: we finished a download AND this model's weights are still on disk.
    /// Remembered, because the screens ask for it all the time; `refresh` looks again.
    private(set) var isInstalled = false

    private func checkDisk() {
        let onDisk = weightsOnDisk
        if !onDisk { UserDefaults.standard.set(false, forKey: Self.installedKey) }
        isInstalled = onDisk && UserDefaults.standard.bool(forKey: Self.installedKey)
    }

    private static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Models", isDirectory: true)

    /// True when a .safetensors file of the chosen model is still in the Models folder.
    private var weightsOnDisk: Bool {
        let root = Self.root
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return false }
        for case let url as URL in files where url.pathExtension == "safetensors" && url.path.contains(variant.folderName) {
            return true
        }
        return false
    }

    /// Deletes downloads of models Umbra no longer uses (the old Qwen 3.5), freeing their space.
    private static func removeOldModels() {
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
        checkDisk()
        if !isInstalled, state != .notInstalled {
            dropContainer()
            state = .notInstalled
        }
    }
    var isReady: Bool { state == .ready }

    /// Where the weights live: Application Support, which iOS never clears on its own.
    static var folder: URL {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var marked = root
        try? marked.setResourceValues(values)
        return root
    }

    init(isUITesting: Bool) {
        guard !isUITesting else { return }
        Self.removeOldModels()
        checkDisk()
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.memoryIsLow() }
        }
    }

    /// iOS is running out of memory. During an answer the model stays: that ends by itself when it gets too tight.
    private func memoryIsLow() {
        guard state == .ready, !isAnswering else { return }
        AppLog.info("Memory is low: the model goes", "ai")
        unload()
    }

    /// Downloads (first time) and loads the model. Safe to call again; it does nothing while busy.
    func install() {
        guard task == nil, state != .ready else { return }
        let isDownload = !isInstalled
        state = isDownload ? .downloading(0) : .loading
        let earlier = stopped
        task = Task { [weak self] in
            // Two models at once don't fit in memory.
            await earlier?.value
            guard !Task.isCancelled else { return }
            await self?.load()
            // Stopped on the way: whoever did that has set the state, and `task` may be a new one.
            guard !Task.isCancelled, let self else { return }
            self.task = nil
            // Downloaded. It wakes up again for your first question.
            if isDownload, !self.isAnswering { self.unload() }
        }
    }

    private func stop() {
        task?.cancel()
        if state == .loading { stopped = task }
        task = nil
    }

    #if canImport(MLXLLM)
    private func dropContainer() {
        guard container != nil else { return }
        container = nil
        training = nil
        trainingIsOn = false
        Memory.clearCache()
    }

    private func load() async {
        // Don't start something iOS would close the app for.
        let free = UInt64(os_proc_available_memory())
        AppLog.info("Loading \(variant.displayName) (installed: \(isInstalled)), free memory \(AppLog.freeMemory)", "ai")
        if free > 0, free < variant.neededBytes {
            let gb = { (bytes: UInt64) in String(format: "%.1f GB", Double(bytes) / 1_000_000_000) }
            state = .failed("iOS gives Umbra \(gb(free)) of memory right now; the \(variant.title) model needs about \(gb(variant.neededBytes)). \(variant == .light ? "Close some apps and try again." : "Tap its name at the top and pick Light, or close some apps.")")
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
            let added = await addTraining(to: loaded)
            // Umbra went to the background in the meantime: let it go again.
            guard !Task.isCancelled else { return }
            container = loaded
            training = added
            trainingIsOn = added != nil
            AppLog.info("\(variant.displayName) ready, free memory \(AppLog.freeMemory)", "ai")
            UserDefaults.standard.set(true, forKey: Self.installedKey)
            checkDisk()
            state = .ready
        } catch {
            guard !Task.isCancelled else { return }
            if error is CancellationError {
                state = .notInstalled
            } else if error is MLXError {
                AppLog.error("Loading failed: \(error.localizedDescription)", "ai")
                state = .failed("Umbra AI couldn't start. Close Umbra and open it again. The error log in Profile says what went wrong.")
            } else {
                AppLog.error("Download or load failed: \(error)", "ai")
                state = .failed("Download failed. Check your Wi-Fi and try again.")
            }
        }
    }
    #else
    private func dropContainer() {}
    private func load() async { state = .failed("This test build has no AI engine.") }
    #endif

    /// Frees the memory (the model stays downloaded).
    func unload() {
        // A download keeps going; only loading into memory is stopped.
        if state == .loading, isInstalled { stop() }
        dropContainer()
        if state == .ready || (state == .loading && isInstalled) { state = .notInstalled }
    }

    /// Loads the model if it's downloaded but asleep, and waits (up to 3 min: the first time it may still
    /// fetch the extra training) until it's ready.
    func ensureLoaded() async -> Bool {
        if isReady { return true }
        guard isInstalled else { return false }
        install()
        for _ in 0..<900 where state == .loading || task != nil {
            try? await Task.sleep(for: .milliseconds(200))
        }
        return isReady
    }

    /// Deletes the download.
    func remove() {
        stop()
        dropContainer()
        try? FileManager.default.removeItem(at: Self.root)
        UserDefaults.standard.set(false, forKey: Self.installedKey)
        isInstalled = false
        state = .notInstalled
    }
}
