/// Puts speech recognition results back together. On the iPhone, recognition starts a new piece
/// after a pause, so keeping only the latest result loses everything said before it.
public struct TranscriptPieces: Equatable, Sendable {
    private var finished: [String] = []
    private var current = ""

    public init() {}

    /// Everything heard so far.
    public var text: String {
        (finished + [current]).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// `complete` means the recogniser is done with this piece and will start a new one.
    public mutating func hear(_ heard: String, complete: Bool) {
        let heard = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        // An empty or repeated result must never wipe or double what's already there.
        guard !heard.isEmpty else { return }
        if complete {
            let whole = finished.joined(separator: " ")
            if !whole.isEmpty, heard.hasPrefix(whole) {
                finished = [heard]
            } else if finished.last != heard {
                finished.append(heard)
            }
            current = ""
        } else if finished.last != heard {
            current = heard
        }
    }
}
