import Foundation

/// Sends a firmware image you supply to the band, using the band's own update commands.
///
/// The big picture (the same four steps the band's own updater uses):
///  1. `startLoad` (0x8E): tell the band a new image is coming.
///  2. `loadData` (0x8F): send the image in 128-byte blocks, each one acked before the next.
///  3. `verifyImage` (0x53): ask the band to check what it now holds. This only *reads*.
///  4. `processImage` (0x90): install it. This is the commit, and it only happens after an
///     explicit `commit()` call that the UI makes once you confirm.
///
/// Rules this follows (matching OpenStrap's behaviour, written independently):
///  - exactly one command in flight; a reply must echo that command and its sequence
///  - nothing is ever retried; the commit is never sent twice
///  - a cancel never cuts a command off mid-flight: the flash keeps the link until the band
///    answers (or times out), then stops, so nothing else talks over a half-sent block
///  - a cancel, drop or silence during the commit is "unknown", never "rejected"
///
/// What this does NOT do: it never downloads, bundles, patches or signs firmware, and it never
/// creates or bypasses a membership token. Umbra cannot check the image itself. Whether the band
/// refuses a wrong or older image is NOT proven, and installing older firmware is not proven to
/// bring back data on a band that needs a signed membership token.
///
/// Approach reimplemented in Swift from the WHOOP 5 update protocol; the Dart original lives in
/// OpenStrap's `firmware_flash.dart` (AGPL). See docs/ACKNOWLEDGEMENTS.md. No OpenStrap code is copied.
public struct FirmwareFlash: Sendable {
    /// Sends a firmware command with arguments; returns the sequence number used, or nil when the
    /// write could not go out (then nothing reached the band).
    public typealias Send = (WhoopCommand, [UInt8]) -> UInt8?

    /// Bytes per `loadData` block. The length field is one byte, so this must stay ≤ 255.
    public static let chunkSize = 128
    /// Refuse anything larger: a real image is well under this, and this bounds a bad file.
    public static let maxImageBytes = 4 * 1024 * 1024
    /// Don't start (or install) below this battery level: a mid-flash power loss can brick the band.
    public static let minBatteryPercent: Double = 50
    /// First payload byte of every firmware command (the protocol revision the band expects).
    public static let rev1: UInt8 = 0x01
    /// No reply to a staging command for this long: treat the band as gone.
    public static let replyTimeout: TimeInterval = 10
    /// The commit may make the band reboot before it answers; wait a little longer.
    public static let commitTimeout: TimeInterval = 20

    /// The only commands a flash may send. Anything else is refused by `BandManager` while flashing.
    public static let commands: Set<WhoopCommand> = [
        .firmwareStartLoad, .firmwareLoadData, .firmwareVerifyImage, .firmwareProcessImage,
    ]

    /// Band reply results.
    private enum Reply {
        static let success: UInt8 = 1
        static let pending: UInt8 = 2
        static let unsupported: UInt8 = 3
    }

    public enum Outcome: Equatable, Sendable {
        /// Nothing started.
        case idle
        /// Staging in progress (start / sending blocks / verify).
        case running
        /// The band checked the staged image and it passed. Waiting for you to confirm the install.
        case verified
        /// The install command has been sent; waiting for the band's answer.
        case committing
        /// The band accepted and checksummed the image. (Not proof the new firmware is running yet.)
        case committed
        /// The install was sent but its result is unknown (no answer, a drop or a cancel). Check the
        /// firmware version on the band before doing anything else.
        case commitUnknown
        /// Something stopped the flash before the install. The band keeps the firmware it had.
        case rejected(String)
    }

    /// Why a flash (or the install) can't go ahead right now.
    public enum Blocker: Equatable, Sendable {
        case none
        case noImage
        case imageTooLarge
        case bandNotReady
        /// An earlier install's result is still unknown for this band.
        case installUnresolved
        /// Battery is below the floor; nil means it hasn't been read on this connection.
        case batteryTooLow(Double?)

        /// A short line to show the user.
        public var reason: String? {
            switch self {
            case .none: return nil
            case .noImage: return "Choose a firmware image first."
            case .imageTooLarge: return "That file is too large to be a band image."
            case .bandNotReady: return "Connect your band first."
            case .installUnresolved: return "An earlier install's result is unknown. Check the band's firmware version first."
            case .batteryTooLow(let pct):
                if let pct { return "Charge the band to at least 50% first (now \(Int(pct))%)." }
                return "Waiting for the band's battery level on this connection."
            }
        }
    }

    private enum Phase: Equatable, Sendable {
        case idle
        case starting(seq: UInt8)
        case loading(seq: UInt8, offset: Int)
        case verifying(seq: UInt8)
        case verified
        case committing(seq: UInt8)
        case done
    }

    public private(set) var outcome: Outcome = .idle
    /// Total image size in bytes.
    public private(set) var totalBytes = 0
    /// Bytes the band has acknowledged so far.
    public private(set) var bytesSent = 0
    /// The offset of the block the band rejected, if a block failed.
    public private(set) var failureOffset: Int?
    /// A cancel was asked for while a command was in flight; the flash stops at its answer.
    public private(set) var isCancelling = false

    private var phase = Phase.idle
    private var image: [UInt8] = []
    private var lastProgress = Date.distantPast

    public init() {}

    /// True while the flash holds the command channel (from start through commit, including the
    /// verified pause). Nothing else may write to the band while this is true.
    public var isActive: Bool {
        switch phase {
        case .idle, .done: return false
        default: return true
        }
    }

    /// True while a command is waiting for the band's answer (staging or the commit).
    public var isWaitingForBand: Bool {
        switch phase {
        case .starting, .loading, .verifying, .committing: return true
        default: return false
        }
    }

    /// How far the upload has got, 0...1.
    public var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, Double(bytesSent) / Double(totalBytes))
    }

    /// Number of 128-byte blocks an image of this size needs.
    public static func chunkCount(_ imageLength: Int) -> Int {
        guard imageLength > 0 else { return 0 }
        return (imageLength + chunkSize - 1) / chunkSize
    }

    /// Builds one `loadData` payload: rev byte, offset (u32 LE), length, the bytes, then zero
    /// padding so the whole command is 4-byte aligned (the band expects aligned commands; the
    /// length byte tells it where the real data ends).
    public static func loadDataPayload(offset: Int, data: [UInt8]) -> [UInt8] {
        precondition(!data.isEmpty && data.count <= 255, "a loadData block is 1...255 bytes")
        precondition(offset >= 0 && offset <= Int(UInt32.max), "offset out of range")
        var payload: [UInt8] = [rev1]
        payload += LittleEndian.bytes(UInt32(offset))
        payload.append(UInt8(data.count))
        payload += data
        return WhoopFrame.padded(payload)
    }

    /// Why starting is blocked right now, or `.none`.
    /// `batteryPercent` must be a reading taken on the current connection (nil otherwise).
    public static func blocker(imageBytes: Int, batteryPercent: Double?, canFlash: Bool,
                               unresolved: Bool = false) -> Blocker {
        if unresolved { return .installUnresolved }
        if imageBytes <= 0 { return .noImage }
        if imageBytes > maxImageBytes { return .imageTooLarge }
        if !canFlash { return .bandNotReady }
        return batteryBlocker(batteryPercent)
    }

    private static func batteryBlocker(_ pct: Double?) -> Blocker {
        guard let pct else { return .batteryTooLow(nil) }
        return pct < minBatteryPercent ? .batteryTooLow(pct) : .none
    }

    // MARK: - Steps

    /// Begins staging the image. Does nothing if a flash is already active.
    public mutating func start(image: [UInt8], batteryPercent: Double?, canFlash: Bool,
                               unresolved: Bool = false, now: Date, send: Send) {
        guard !isActive else { return }
        let block = Self.blocker(imageBytes: image.count, batteryPercent: batteryPercent,
                                 canFlash: canFlash, unresolved: unresolved)
        self = FirmwareFlash()
        if let reason = block.reason {
            outcome = .rejected(reason)
            return
        }
        self.image = image
        totalBytes = image.count
        guard let sequence = send(.firmwareStartLoad, [Self.rev1]) else {
            outcome = .rejected("The band isn't ready.")
            return
        }
        outcome = .running
        phase = .starting(seq: sequence)
        lastProgress = now
    }

    /// Feed every frame from the band while a flash is active.
    public mutating func receive(_ frame: WhoopFrame, now: Date, send: Send) {
        guard isWaitingForBand, frame.packetType == .commandResponse,
              let response = CommandResponse(frame: frame) else { return }

        switch phase {
        case .starting(let seq) where matches(response, .firmwareStartLoad, seq):
            guard accept(response, failure: "The band refused to start the update.") else { return }
            if stopIfCancelling() { return }
            sendBlock(from: 0, now: now, send: send)

        case .loading(let seq, let offset) where matches(response, .firmwareLoadData, seq):
            guard accept(response, failure: "The band rejected a block of the image.") else {
                failureOffset = offset
                return
            }
            let next = offset + Self.chunkSize
            bytesSent = min(next, totalBytes)
            if stopIfCancelling() { return }
            if next >= totalBytes {
                guard let sequence = send(.firmwareVerifyImage, [Self.rev1]) else { reject("The band isn't ready."); return }
                phase = .verifying(seq: sequence)
                lastProgress = now
            } else {
                sendBlock(from: next, now: now, send: send)
            }

        case .verifying(let seq) where matches(response, .firmwareVerifyImage, seq):
            guard accept(response, failure: "The image failed the band's check.") else { return }
            // A cancel pressed while verify was in flight must never lead to the install offer.
            if stopIfCancelling() { return }
            outcome = .verified
            phase = .verified
            lastProgress = now

        case .committing(let seq) where matches(response, .firmwareProcessImage, seq):
            // "Pending" here can mean the band is already applying the image: keep waiting,
            // and let the timeout turn silence into "unknown" rather than guessing.
            if response.result == Reply.pending { return }
            image = []
            if response.result == Reply.success {
                outcome = .committed
            } else {
                // The band answered no. Nothing was installed.
                outcome = .rejected("The band refused to install the image.")
            }
            phase = .done

        default:
            break
        }
    }

    /// Install the staged image. Only valid once `outcome == .verified`, and the UI calls it only
    /// after the user confirms. Battery is checked again (a reading from this connection, ≥ 50%).
    public mutating func commit(batteryPercent: Double?, now: Date, send: Send) {
        guard case .verified = phase else { return }
        if let reason = Self.batteryBlocker(batteryPercent).reason {
            // Not installed; the staged image stays put and the user can charge and retry.
            outcome = .rejected(reason)
            phase = .done
            return
        }
        guard let sequence = send(.firmwareProcessImage, [Self.rev1]) else {
            // The write never went out, so nothing was installed.
            reject("The band isn't ready. Nothing was installed.")
            return
        }
        outcome = .committing
        phase = .committing(seq: sequence)
        lastProgress = now
    }

    /// Call every couple of seconds while active. Ends a flash the band stopped answering.
    public mutating func checkTimeout(now: Date) {
        guard isActive else { return }
        let waited = now.timeIntervalSince(lastProgress)
        switch phase {
        case .starting, .loading, .verifying:
            if waited > Self.replyTimeout {
                reject(isCancelling ? "Cancelled." : "The band stopped responding.")
            }
        case .committing:
            // No answer to the install: the band may be rebooting. Don't guess that it worked.
            if waited > Self.commitTimeout { markUnknown() }
        case .verified, .idle, .done:
            break
        }
    }

    /// A staging write failed to reach the band (CoreBluetooth reported an error). The band never
    /// got that command, so the flash stops now instead of waiting out the timeout. During the
    /// commit this is ignored: the result stays "waiting" and then "unknown", never "rejected".
    public mutating func writeFailed() {
        switch phase {
        case .starting, .loading, .verifying: reject("A command didn't reach the band.")
        default: break
        }
    }

    /// User cancelled. While a command is in flight the flash waits for its answer first, so the
    /// link isn't handed back mid-transfer. At the verified pause it stops at once (nothing
    /// installed). During the commit a cancel can't undo anything, so it is ignored.
    public mutating func cancel() {
        switch phase {
        case .verified:
            reject("Cancelled. Nothing was installed.")
        case .starting, .loading, .verifying:
            isCancelling = true
        case .committing, .idle, .done:
            break
        }
    }

    /// The link is gone (disconnect or unpair). If it went during the commit, the result is unknown.
    public mutating func connectionLost() {
        guard isActive else { return }
        if case .committing = phase {
            markUnknown()
        } else {
            reject("The band disconnected.")
        }
    }

    // MARK: - Private

    /// A reply belongs to the waiting command when it echoes its opcode and sequence. A reply with
    /// sequence 0 is accepted by opcode alone, which is safe because only one command is ever in flight.
    private func matches(_ response: CommandResponse, _ command: WhoopCommand, _ seq: UInt8) -> Bool {
        response.command == command.rawValue && (response.originSequence == seq || response.originSequence == 0)
    }

    /// Staging replies: success goes on; anything else (failure, pending, unsupported) stops here.
    private mutating func accept(_ response: CommandResponse, failure: String) -> Bool {
        if response.result == Reply.success { return true }
        switch response.result {
        case Reply.pending: reject("The band was busy. Try again.")
        case Reply.unsupported: reject("This band doesn't support firmware updates this way.")
        default: reject(failure)
        }
        return false
    }

    private mutating func stopIfCancelling() -> Bool {
        guard isCancelling else { return false }
        reject("Cancelled.")
        return true
    }

    private mutating func sendBlock(from offset: Int, now: Date, send: Send) {
        let end = min(offset + Self.chunkSize, totalBytes)
        guard offset < end else { reject("Nothing to send."); return }
        let block = Array(image[offset..<end])
        guard let sequence = send(.firmwareLoadData, Self.loadDataPayload(offset: offset, data: block)) else {
            reject("The band isn't ready.")
            return
        }
        phase = .loading(seq: sequence, offset: offset)
        lastProgress = now
    }

    private mutating func reject(_ reason: String) {
        outcome = .rejected(reason)
        phase = .done
        isCancelling = false
        image = []
    }

    private mutating func markUnknown() {
        outcome = .commitUnknown
        phase = .done
        isCancelling = false
        image = []
    }
}
