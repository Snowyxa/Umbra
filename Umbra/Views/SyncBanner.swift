import SwiftUI
import UmbraKit

/// The black box that appears when you pull the dashboard down:
/// a cloud with a check (caught up) or a cross (not synced), plus when it last synced.
struct SyncBanner: View {
    let status: SyncStatus
    let isSyncing: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "cloud.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.paper)
                if !isSyncing {
                    Image(systemName: status.state == .caughtUp ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(status.state == .caughtUp ? Theme.jade : Theme.crimson, Color.black)
                        .background(Circle().fill(Color.black).padding(-1))
                        .offset(x: 5, y: 4)
                }
            }
            .frame(width: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(isSyncing ? "Syncing…" : status.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                Text(isSyncing ? "Getting the latest from your band" : status.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.mist)
            }
            Spacer(minLength: 0)
            if isSyncing {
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

/// Reports how far the dashboard is pulled down past its top, in points.
/// iOS 18 reads it from the scroll view directly; iOS 17 uses a position marker in the content.
struct PullDistanceReader: ViewModifier {
    let onChange: (CGFloat) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                -(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, newValue in
                onChange(newValue)
            }
        } else {
            content.onPreferenceChange(PullOffsetKey.self) { onChange($0) }
        }
    }
}

struct PullOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
