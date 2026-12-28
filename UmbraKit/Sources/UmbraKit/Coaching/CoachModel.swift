import Foundation

/// The AI models the Coach can run on (see `LocalModel` in the app). The raw values are what's saved on the phone:
/// `light` is Qwen 3 and was called "standard" by older versions. "smarter" was Large (Qwen 3 4B), taken out
/// Dec 28 2026: Standard does as well or better and is smaller.
public enum CoachModel: String, CaseIterable, Identifiable, Sendable {
    case light = "standard", mini

    public var id: String { rawValue }

    private static let large = "smarter"

    /// The model to use, from what was saved. `hasModel`: a download was finished once.
    public static func saved(_ raw: String?, hasModel: Bool) -> CoachModel {
        if let found = raw.flatMap(CoachModel.init(rawValue:)) { return found }
        if wasRemoved(raw) { return .mini }
        // Older versions didn't save a choice for the light one: who has a model without a choice, has that one.
        return hasModel ? .light : .mini
    }

    /// The saved choice is a model that's no longer there.
    public static func wasRemoved(_ raw: String?) -> Bool { raw == large }

    /// A downloaded model Umbra no longer uses (Large, the old Qwen 3.5): it's deleted to free the space.
    public static func isUnused(folder: String) -> Bool {
        folder.hasPrefix("models--") && !allCases.contains { $0.folderName == folder }
    }

    private func pick<T>(_ light: T, _ mini: T) -> T {
        self == .light ? light : mini
    }

    public var repo: String { pick("mlx-community/Qwen3-1.7B-4bit", "mlx-community/MiniCPM5-2B-mlx-4Bit") }
    /// The exact version of the files on Hugging Face, so nobody can swap them for others later.
    /// For Qwen it's the only version there has been since Umbra started, so a phone that already has the model keeps it.
    public var revision: String { pick("3b1b1768f8f8cf8351c712464f906e86c2b8269e", "86ad5182c5a8532a4681ab972011d34c3b89477a") }
    /// The folder name the download lands in, used to check it's on disk.
    public var folderName: String { "models--" + repo.replacingOccurrences(of: "/", with: "--") }
    public var displayName: String { pick("Qwen 3 1.7B", "MiniCPM5 2B") }
    public var title: String { pick("Light", "Standard") }
    public var downloadSize: String { pick("1.0 GB", "1.5 GB") }
    /// How smart it is, out of `mostSmart`: the dots next to its name.
    public var smartness: Int { pick(1, 2) }
    public static let mostSmart = 2
    public var summary: String { pick("Smallest, simpler answers", "Best choice. English only") }
    /// Free memory needed to run it: the weights plus room to read a question and answer it.
    public var neededBytes: UInt64 { pick(1_500_000_000, 1_950_000_000) }
    /// Memory for each token it reads or writes: layers x heads x 2 (keys, values) x 128 numbers x 2 bytes.
    public var bytesPerToken: Int { pick(28 * 8, 42 * 2) * 2 * 128 * 2 }
    public var isEnglishOnly: Bool { self == .mini }
    /// It writes its orders in its answer, in a way the AI engine doesn't know (see `CoachToolText`).
    public var writesToolsAsText: Bool { self == .mini }
}
