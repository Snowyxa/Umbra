import CryptoKit
import SwiftUI
import UmbraKit
import UniformTypeIdentifiers

/// Install a firmware image you supply onto the band.
///
/// This uses the band's own update commands (start → send blocks → verify → install). Umbra does
/// not download, bundle or change any firmware, and it can't check the image itself. Installing can
/// brick the band, so the install sits behind an explicit confirmation, a fresh ≥50% battery
/// reading and the band's own verify step, and you can't leave this screen mid-transfer.
struct FirmwareFlashView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var picking = false
    @State private var picked: PickedImage?
    @State private var readError: String?
    @State private var confirmingInstall = false

    struct PickedImage: Equatable {
        var name: String
        var bytes: [UInt8]
        var fingerprint: String
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    warning
                    content
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .interactiveDismissDisabled(isBusy)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data]) { result in
            handlePick(result)
        }
    }

    // MARK: - Pieces

    private var topBar: some View {
        ZStack {
            Text("INSTALL FIRMWARE")
                .font(.umbraWide(14))
                .tracking(1.6)
                .foregroundStyle(Theme.paper)
            HStack {
                Button { close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .disabled(isBusy)
                .opacity(isBusy ? 0.3 : 1)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("closeFirmware")
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private var warning: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 18))
                .foregroundStyle(Theme.crimson)
            VStack(alignment: .leading, spacing: 6) {
                Text("This flashes your real band")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                Text("You pick the image file yourself, and Umbra can't check it. It isn't proven that the band refuses a wrong or older image, or that older firmware brings your data back. If the install is interrupted or the image is wrong, the band can be bricked. Only use an image you trust, and keep the band close and charged.")
                    .font(.umbraWide(14))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(Theme.crimson.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.crimson.opacity(0.4), lineWidth: 1))
    }

    @ViewBuilder
    private var content: some View {
        switch model.band.firmwareOutcome {
        case .idle, .rejected:
            if model.band.firmwareUnresolved { unresolved } else { pickAndStage }
        case .running:
            staging
        case .verified:
            verified
        case .committing:
            installing
        case .committed:
            finished(title: "Image installed", detail: "The band accepted the image and is checksumming it. It may reboot. Check the firmware version on the Advanced page once it reconnects.", good: true)
        case .commitUnknown:
            unresolved
        }
    }

    private var pickAndStage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button { picking = true } label: {
                rowLabel(icon: "doc.badge.plus", title: picked == nil ? "CHOOSE IMAGE FILE" : "CHOOSE A DIFFERENT FILE")
            }
            .buttonStyle(.plain)

            if let readError {
                Text(readError).font(.umbraWide(14)).foregroundStyle(Theme.crimson)
            }

            if let picked {
                VStack(alignment: .leading, spacing: 8) {
                    infoLine("File", picked.name)
                    infoLine("Size", ByteCountFormatter.string(fromByteCount: Int64(picked.bytes.count), countStyle: .binary))
                    infoLine("SHA-256", picked.fingerprint)
                }
                .padding(14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                let blocker = model.band.firmwareBlocker(imageBytes: picked.bytes.count)
                if let reason = blocker.reason {
                    Text(reason).font(.umbraWide(14)).foregroundStyle(Theme.amber)
                }
                Button { model.band.startFirmwareFlash(image: picked.bytes) } label: {
                    rowLabel(icon: "arrow.down.circle", title: "STAGE IMAGE ON BAND")
                }
                .buttonStyle(.plain)
                .disabled(blocker != FirmwareFlash.Blocker.none)
                .opacity(blocker == FirmwareFlash.Blocker.none ? 1 : 0.4)
                .accessibilityIdentifier("stageFirmware")
                Text("Staging copies the image to the band and asks it to check it. Nothing is installed until you confirm the next step.")
                    .font(.umbraWide(13)).foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if case .rejected(let reason) = model.band.firmwareOutcome {
                Text(reason).font(.umbraWide(14, .semibold)).foregroundStyle(Theme.crimson)
            }
        }
    }

    private var staging: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("STAGING IMAGE…").font(.umbraWide(14)).tracking(1.2).foregroundStyle(Theme.paper)
            ProgressView(value: model.band.firmwareProgress)
                .tint(Theme.accent)
            Text("\(Int(model.band.firmwareProgress * 100))%").font(.umbraNumber(28)).foregroundStyle(Theme.paper)
            Text(model.band.firmwareCancelling
                 ? "Cancelling… waiting for the band to answer the last block."
                 : "Keep Umbra open and the band close by.")
                .font(.umbraWide(14)).foregroundStyle(Theme.mist)
            if !model.band.firmwareCancelling { cancelButton }
        }
    }

    private var verified: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.jade)
                Text("Image staged and checked").font(.umbraWide(16, .semibold)).foregroundStyle(Theme.paper)
            }
            Text("The band's own check passed. The last step installs it and can't be undone. Make sure the band is charged and stays close.")
                .font(.umbraWide(14)).foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
            Button { confirmingInstall = true } label: {
                rowLabel(icon: "bolt.circle", title: "INSTALL NOW", tint: Theme.crimson)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("installFirmware")
            cancelButton
        }
        .confirmationDialog("Install this firmware?", isPresented: $confirmingInstall, titleVisibility: .visible) {
            Button("Install", role: .destructive) { model.band.commitFirmware() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This installs the image on your band. It can't be undone, and if it's interrupted the band can be bricked.")
        }
    }

    private var installing: some View {
        VStack(alignment: .leading, spacing: 14) {
            ProgressView().tint(Theme.accent)
            Text("Installing… don't close Umbra or move the band.")
                .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var unresolved: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "questionmark.circle.fill").foregroundStyle(Theme.amber)
                Text("Install result unknown").font(.umbraWide(16, .semibold)).foregroundStyle(Theme.paper)
            }
            Text("The install was sent, but Umbra doesn't know if it worked (the band went quiet or disconnected). It may be rebooting to apply the image. Wait for it to reconnect, then check the firmware version on the Advanced page. Umbra won't start another flash, or download history, until you confirm you've checked.")
                .font(.umbraWide(14)).foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.band.acknowledgeFirmwareUnresolved(); picked = nil } label: {
                rowLabel(icon: "checkmark.circle", title: "I CHECKED THE BAND")
            }
            .buttonStyle(.plain)
        }
    }

    private func finished(title: String, detail: String, good: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: good ? "checkmark.seal.fill" : "xmark.seal.fill")
                    .foregroundStyle(good ? Theme.jade : Theme.crimson)
                Text(title).font(.umbraWide(16, .semibold)).foregroundStyle(Theme.paper)
            }
            Text(detail).font(.umbraWide(14)).foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.band.clearFirmwareResult(); picked = nil; dismiss() } label: {
                rowLabel(icon: "checkmark", title: "DONE")
            }
            .buttonStyle(.plain)
        }
    }

    private var cancelButton: some View {
        Button(role: .destructive) { model.band.cancelFirmware() } label: {
            Text("Cancel").font(.umbraWide(14, .semibold)).foregroundStyle(Theme.crimson)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bits

    /// True while a command is in flight (staging or installing): the screen can't be left then.
    private var isBusy: Bool {
        switch model.band.firmwareOutcome {
        case .running, .committing: return true
        default: return false
        }
    }

    /// Leaving at the verified pause abandons the staged image (nothing is installed).
    private func close() {
        if model.band.firmwareOutcome == .verified { model.band.cancelFirmware() }
        model.band.clearFirmwareResult()
        dismiss()
    }

    private func rowLabel(icon: String, title: String, tint: Color = Theme.accent) -> some View {
        HStack(spacing: 20) {
            Image(systemName: icon).font(.system(size: 24, weight: .light)).foregroundStyle(tint).frame(width: 32)
            Text(title).font(.umbraWide(14)).tracking(1.2).foregroundStyle(Theme.paper)
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(height: 68)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
    }

    private func infoLine(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.umbraWide(13)).foregroundStyle(Theme.mist)
            Spacer()
            Text(value).font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.paper).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
        }
    }

    private func handlePick(_ result: Result<URL, Error>) {
        readError = nil
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            // Look at the size first: a huge file wouldn't fit in memory.
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > FirmwareFlash.maxImageBytes {
                picked = nil
                readError = FirmwareFlash.Blocker.imageTooLarge.reason
                return
            }
            let data = try Data(contentsOf: url)
            let hash = SHA256.hash(data: data)
            let fingerprint = hash.map { String(format: "%02x", $0) }.joined()
            picked = PickedImage(name: url.lastPathComponent, bytes: [UInt8](data), fingerprint: fingerprint)
        } catch {
            readError = "Couldn't read that file: \(error.localizedDescription)"
        }
    }
}
