import SwiftUI
import UmbraKit

/// The black box that appears when you pull the dashboard down:
/// a cloud with a check (caught up) or a cross (not synced), plus when it last synced.
struct SyncBanner: View {
    let status: SyncStatus
    let isSyncing: Bool

    var body: some View {
        let syncing = isSyncing || status.state == .syncing
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "cloud.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.paper)
                if !syncing {
                    Image(systemName: status.state == .caughtUp ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(status.state == .caughtUp ? Theme.jade : Theme.crimson, Color.black)
                        .background(Circle().fill(Color.black).padding(-1))
                        .offset(x: 5, y: 4)
                }
            }
            .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(syncing ? "Syncing…" : status.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                Text(syncing ? "Getting the latest from your band" : status.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.mist)
            }
            Spacer(minLength: 0)
            if syncing {
                UmbraLoader(size: 22)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.hairline, lineWidth: 0.5))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("syncBanner")
    }
}
