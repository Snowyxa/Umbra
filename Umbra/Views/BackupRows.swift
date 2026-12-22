import SwiftUI
import UniformTypeIdentifiers
import UmbraKit

/// Settings → Data and help → Backup. Shows when your data was last saved somewhere safe,
/// opens the automatic backups in Files, exports a copy and restores one.
struct BackupRows: View {
    @State private var isPicking = false
    @State private var lastBackup = BackupService.lastBackup
    @State private var lastFolderBackup = BackupService.lastFolderBackup
    @State private var folderError = BackupService.folderError
    @State private var isWorking = false
    @State private var exported: LogFile?
    @State private var pendingRestore: BackupArchive?
    @State private var message: String?

    private struct LogFile: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    var body: some View {
        ProfileRow(title: "Saved on this iPhone") {
            Text(lastBackup.map(Self.when) ?? "Not yet")
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
        }
        .accessibilityIdentifier("backupLifeboat")
        RowDivider()

        Button {
            BackupService.showInFiles { message = "Open the Files app, then On My iPhone → Umbra → Backups." }
        } label: {
            ProfileRow(title: "View backups in Files") {
                HStack(spacing: 6) {
                    Text(lastFolderBackup.map(Self.when) ?? "None yet")
                        .font(.umbraWide(15, .medium))
                        .foregroundStyle(Theme.mist)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.mist)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("backupFolder")
        RowDivider()

        Button { backUp() } label: {
            ProfileRow(title: "Back up now") {
                if isWorking {
                    ProgressView().tint(Theme.accent)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .disabled(isWorking)
        .accessibilityIdentifier("backupNow")
        RowDivider()

        Button { export() } label: {
            ProfileRow(title: "Export backup") {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("backupExport")
        RowDivider()

        Button { isPicking = true } label: {
            ProfileRow(title: "Restore from file") { EmptyView() }
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("backupRestore")

        Text(footnote)
            .font(.footnote)
            .foregroundStyle(folderError == nil ? Theme.mist : Theme.accent)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 6)
            .onAppear { refresh() }
            .fileImporter(
                isPresented: $isPicking,
                allowedContentTypes: [.item]
            ) { result in
                guard case .success(let url) = result else { return }
                openBackup(url)
            }
            .sheet(item: $exported) { file in
                ShareSheet(items: [file.url]).presentationDetents([.medium, .large])
            }
            .confirmationDialog(
                "Restore the backup of \(pendingRestore.map { Self.when($0.createdAt) } ?? "")?",
                isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                titleVisibility: .visible
            ) {
                Button("Restore and close Umbra", role: .destructive) {
                    if let archive = pendingRestore { BackupService.restore(archive) }
                    // Everything is loaded from disk at start, so Umbra reopens with the backup.
                    exit(0)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This replaces what's in Umbra now. Umbra closes; open it again to see your data.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
    }

    private var footnote: String {
        if let folderError { return folderError }
        return "All automatic. Your profile, settings, training and recipes survive deleting Umbra and come back when you reinstall with the same Apple ID. The full backups, with heart rate and recipe photos, are in Files, but iOS deletes that folder together with the app. Use Export backup to save one in iCloud Drive before you delete Umbra or change phones."
    }

    private func refresh() {
        lastBackup = BackupService.lastBackup
        lastFolderBackup = BackupService.lastFolderBackup
        folderError = BackupService.folderError
    }

    private func backUp() {
        isWorking = true
        BackupService.backUpNow {
            isWorking = false
            refresh()
        }
    }

    private func export() {
        do {
            exported = LogFile(url: try BackupService.exportFile())
        } catch {
            message = "Couldn't make the backup file."
        }
    }

    private func openBackup(_ url: URL) {
        do {
            pendingRestore = try BackupService.readFile(url)
        } catch BackupArchive.ArchiveError.newerVersion {
            message = "This backup is from a newer Umbra. Update Umbra first."
        } catch {
            message = "That file isn't an Umbra backup."
        }
    }

    static func when(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Today \(date.formatted(date: .omitted, time: .shortened))" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}
