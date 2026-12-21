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
/// What this does NOT do: it never downloads, bundles, patches or signs firmware, and it
/// never creates or bypasses a membership token. You pick the image file yourself, and the
/// band's own bootloader is still the one that decides whether to accept it — a modified or
/// unsigned image, or a downgrade the band won't allow, gets rejected by the band, not here.
///
/// Approach reimplemented in Swift from the WHOOP 5 update protocol; the Dart original lives in
/// OpenStrap's `firmware_flash.dart` (AGPL). See ACKNOWLEDGEMENTS.md. No OpenStrap code is copied.
///
/// ⚠️ Flashing firmware can brick the band if it is interrupted or the image is wrong. The guards
/// here (≥50% battery, size cap, verify-before-commit, explicit confirm) lower that risk, not to zero.
public struct FirmwareFlash: Sendable {
    /// Sends a command with arguments; returns the sequence number used, or nil when the band isn't ready.
    public typealias Send = (WhoopCommand, [UInt8]) -> UInt8?

    /// Bytes per `loadData` block. The length field is one byte, so this must stay ≤ 255.
    public static let chunkSize = 128
    /// Refuse anything larger: a real image is well under this, and this bounds a bad file.
    public static let maxImageBytes = 4 * 1024 * 1024
    /// Don't start a flash below this battery level (a mid-flash power loss can brick the band).
    public static let minBatteryPercent: Double = 50
    /// First payload byte of every firmware command (the protocol revision the band expects).
    public static let rev1: UInt8 = 0x01
    /// No reply to a staging command for this long: treat the band as gone.
    public static let replyTimeout: TimeInterval = 10
    /// The commit may make the band reboot before it answers; wait a little longer.
    public static let commitTimeout: TimeInterval = 20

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
        /// The install was sent but the band never answered (it may be rebooting). Check the
        /// firmware version on the band, then call `acknowledgeUnresolved()`.
        case commitUnknown
        /// Something stopped the flash. The band keeps whatever it had before the commit.
        case rejected(String)
    }

    /// Why a flash can't start right now.
    public enum Blocker: Equatable, Sendable {
        case none
        case noImage
        case imageTooLarge
        case bandNotReady
        /// Battery is below the floor; nil means the level is unknown.
        case batteryTooLow(Double?)

        /// A short line to show the user.
        public var reason: String? {
            switch self {
            case .none: return nil
            case .noImage: return "Choose a firmware image first."
            case .imageTooLarge: return "That file is too large to be a band image."
            case .bandNotReady: return "Connect your band first."
            case .batteryTooLow(let pct):
                if let pct { return "Charge the band to at least 50% first (now \(Int(pct))%)." }
                return "Charge the band to at least 50% first."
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

    private var phase = Phase.idle
    private var image: [UInt8] = []
    private var lastProgress = Date.distantPast

    public init() {}

    /// True while the flash holds the command channel (from start through commit, including the
    /// verified pause). History sync and other traffic should stand aside while this is true.
    public var isActive: Bool {
        switch phase {
        case .idle, .done: return false
        default: return true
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

    /// Builds one `loadData` payload: rev byte, offset (u32 LE), length, then the bytes.
    /// Throws nothing; the caller keeps `data` ≤ 255 bytes.
    public static func loadDataPayload(offset: Int, data: [UInt8]) -> [UInt8] {
        precondition(data.count <= 255, "a loadData block is one length byte, so ≤ 255 bytes")
        precondition(offset >= 0 && offset <= Int(UInt32.max), "offset out of range")
        var payload: [UInt8] = [rev1]
        payload += LittleEndian.bytes(UInt32(offset))
        payload.append(UInt8(data.count))
        payload += data
        return payload
    }

    /// Why starting is blocked right now, or `.none`.
    public static func blocker(imageBytes: Int, batteryPercent: Double?, canFlash: Bool) -> Blocker {
        if imageBytes <= 0 { return .noImage }
        if imageBytes > maxImageBytes { return .imageTooLarge }
        if !canFlash { return .bandNotReady }
        guard let pct = batteryPercent else { return .batteryTooLow(nil) }
        if pct < minBatteryPercent { return .batteryTooLow(pct) }
        return .none
    }

    // MARK: - Steps

    /// Begins staging the image. Does nothing if a flash is already active.
    public mutating func start(image: [UInt8], batteryPercent: Double?, canFlash: Bool, now: Date, send: Send) {
        guard !isActive else { return }
        let block = Self.blocker(imageBytes: image.count, batteryPercent: batteryPercent, canFlash: canFlash)
        if let reason = block.reason {
            self = FirmwareFlash()
            outcome = .rejected(reason)
            return
        }
        self = FirmwareFlash()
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
        guard isActive, frame.packetType == .commandResponse, let response = CommandResponse(frame: frame) else { return }
        // Result 2 means "busy, a real answer follows"; wait for it.
        if response.result == 2 { return }

        switch phase {
        case .starting(let expected)
            where response.command == WhoopCommand.firmwareStartLoad.rawValue && response.originSequence == expected:
            guard response.result == 1 else { reject("The band refused to start the update."); return }
            sendBlock(from: 0, now: now, send: send)

        case .loading(let expected, let offset)
            where response.command == WhoopCommand.firmwareLoadData.rawValue && response.originSequence == expected:
            guard response.result == 1 else {
                failureOffset = offset
                reject("The band rejected a block of the image.")
                return
            }
            let next = offset + Self.chunkSize
            bytesSent = min(next, totalBytes)
            if next >= totalBytes {
                guard let sequence = send(.firmwareVerifyImage, [Self.rev1]) else { reject("The band isn't ready."); return }
                phase = .verifying(seq: sequence)
                lastProgress = now
            } else {
                sendBlock(from: next, now: now, send: send)
            }

        case .verifying(let expected)
            where response.command == WhoopCommand.firmwareVerifyImage.rawValue && response.originSequence == expected:
            guard response.result == 1 else { reject("The image failed the band's check."); return }
            outcome = .verified
            phase = .verified
            lastProgress = now

        case .committing(let expected)
            where response.command == WhoopCommand.firmwareProcessImage.rawValue && response.originSequence == expected:
            guard response.result == 1 else { reject("The band refused to install the image."); return }
            outcome = .committed
            phase = .done

        default:
            break
        }
    }

    /// Install the staged image. Only valid once `outcome == .verified`, and the UI calls it
    /// only after the user confirms. This is the destructive, hard-to-undo step.
    public mutating func commit(now: Date, send: Send) {
        guard case .verified = phase else { return }
        guard let sequence = send(.firmwareProcessImage, [Self.rev1]) else { reject("The band isn't ready."); return }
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
            if waited > Self.replyTimeout { reject("The band stopped responding.") }
        case .committing:
            // No answer to the install: the band may be rebooting. Don't guess that it worked.
            if waited > Self.commitTimeout {
                outcome = .commitUnknown
                phase = .done
            }
        case .verified, .idle, .done:
            break
        }
    }

    /// User cancelled before the commit.
    public mutating func cancel(reason: String = "Cancelled.") {
        guard isActive else { return }
        reject(reason)
    }

    /// The band dropped the connection. If it dropped during the commit, we can't know the result.
    public mutating func connectionLost() {
        guard isActive else { return }
        if case .committing = phase {
            outcome = .commitUnknown
        } else {
            outcome = .rejected("The band disconnected.")
        }
        phase = .done
    }

    /// Clears a `commitUnknown` after the user has checked the band's firmware version.
    public mutating func acknowledgeUnresolved() {
        guard outcome == .commitUnknown else { return }
        self = FirmwareFlash()
    }

    // MARK: - Private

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
    }
}
