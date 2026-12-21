import SwiftUI
import UmbraKit

/// The black box above the dashboard, like WHOOP's:
/// - syncing: "Syncing", the last sync time in orange, and an orange turning ring;
/// - done: "Data caught up", "Synced to" the time in green, and a green check;
/// - not synced (no band): "Not synced", when it last synced, and a red cross.
struct SyncBanner: View {
    enum Phase: Equatable {
        case syncing(lastSynced: String)
        case caughtUp(time: String)
        case notSynced(title: String, detail: String)

        /// What the box says for a sync status (the peek above the header, before you let go).
        static func from(_ status: SyncStatus, lastSynced: String, syncedTime: String) -> Phase {
            switch status.state {
            case .syncing: return .syncing(lastSynced: lastSynced)
            case .caughtUp: return .caughtUp(time: syncedTime)
            case .behind, .never: return .notSynced(title: status.title, detail: status.detail)
            }
        }
    }

    let phase: Phase

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "cloud.fill")
                .font(.system(size: 22))
                .foregroundStyle(Theme.paper)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                detail
                    .font(.system(size: 12, weight: .medium))
            }
            .contentTransition(.opacity)

            Spacer(minLength: 0)

            switch phase {
            case .syncing:
                SyncSpinner(color: Theme.orange, lineWidth: 2.5)
                    .frame(width: 22, height: 22)
                    .transition(.opacity)
            case .caughtUp:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.connected)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            case .notSynced:
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.crimson)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.hairline, lineWidth: 0.5))
        .animation(.easeInOut(duration: 0.25), value: phase)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch phase {
        case .syncing: return "Syncing"
        case .caughtUp: return "Data caught up"
        case .notSynced(let title, _): return title
        }
    }

    @ViewBuilder private var detail: some View {
        switch phase {
        case .syncing(let lastSynced):
            Text("Last synced \(lastSynced)").foregroundStyle(Theme.orange)
        case .caughtUp(let time):
            (Text("Synced to ").foregroundStyle(Theme.mist) + Text(time).foregroundStyle(Theme.connected))
        case .notSynced(_, let detail):
            Text(detail).foregroundStyle(Theme.mist)
        }
    }
}
