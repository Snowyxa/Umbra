import SwiftUI
import UmbraKit

/// The black box above the dashboard, like WHOOP's:
/// - syncing (only for a real gap): "Syncing", the last sync time in orange, and an orange turning ring;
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
            case .disconnected, .never: return .notSynced(title: status.title, detail: status.detail)
            }
        }
    }

    let phase: Phase

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "cloud")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Theme.paper)
            Text(title)
                .textCase(.uppercase)
                .font(.umbraWide(12, .bold))
                .tracking(1.2)
                .foregroundStyle(Theme.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                switch phase {
                case .syncing(let lastSynced):
                    Text("LAST SYNCED").foregroundStyle(Theme.paper)
                    Text(lastSynced.uppercased()).foregroundStyle(Theme.orange)
                case .caughtUp(let time):
                    Text("SYNCED TO").foregroundStyle(Theme.paper)
                    Text(time).foregroundStyle(Theme.connected)
                case .notSynced(_, let detail):
                    Text(detail.uppercased()).foregroundStyle(Theme.mist).lineLimit(2).multilineTextAlignment(.trailing)
                }
            }
            .font(.umbraWide(11, .bold))
            .tracking(0.8)
            .contentTransition(.opacity)
            Group {
                switch phase {
                case .syncing:
                    SyncSpinner(color: Theme.orange, lineWidth: 2.2).frame(width: 18, height: 18)
                case .caughtUp:
                    Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.connected)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                case .notSynced:
                    Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.crimson)
                }
            }
            .frame(width: 20)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
}
