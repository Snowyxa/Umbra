import SwiftUI

// MARK: - The blade as a path

/// The centre line of the blade in the LogoMark image, from the short tip, down through the
/// shadow at the bottom, up to the tall tip. Points are 0...1 of the image; made by design/brand.py.
struct ULetterPath: Shape {
    static let points: [(CGFloat, CGFloat)] = [
        (0.1686, 0.3931),
        (0.1722, 0.4095),
        (0.1759, 0.4257),
        (0.1798, 0.4417),
        (0.1837, 0.4575),
        (0.1878, 0.4731),
        (0.1920, 0.4884),
        (0.1962, 0.5035),
        (0.2007, 0.5183),
        (0.2052, 0.5329),
        (0.2099, 0.5473),
        (0.2146, 0.5614),
        (0.2196, 0.5752),
        (0.2246, 0.5888),
        (0.2298, 0.6021),
        (0.2351, 0.6151),
        (0.2405, 0.6278),
        (0.2461, 0.6402),
        (0.2518, 0.6524),
        (0.2577, 0.6642),
        (0.2637, 0.6757),
        (0.2699, 0.6869),
        (0.2762, 0.6977),
        (0.2827, 0.7082),
        (0.2893, 0.7184),
        (0.2961, 0.7283),
        (0.3030, 0.7378),
        (0.3101, 0.7469),
        (0.3173, 0.7557),
        (0.3248, 0.7641),
        (0.3324, 0.7721),
        (0.3401, 0.7798),
        (0.3480, 0.7870),
        (0.3561, 0.7939),
        (0.3644, 0.8004),
        (0.3729, 0.8065),
        (0.3815, 0.8121),
        (0.3903, 0.8174),
        (0.3993, 0.8222),
        (0.4085, 0.8266),
        (0.4179, 0.8305),
        (0.4275, 0.8340),
        (0.4372, 0.8371),
        (0.4472, 0.8397),
        (0.4574, 0.8419),
        (0.4677, 0.8435),
        (0.4783, 0.8447),
        (0.4890, 0.8455),
        (0.5000, 0.8457),
        (0.5117, 0.8453),
        (0.5232, 0.8442),
        (0.5344, 0.8424),
        (0.5455, 0.8398),
        (0.5563, 0.8365),
        (0.5670, 0.8325),
        (0.5774, 0.8278),
        (0.5876, 0.8223),
        (0.5976, 0.8161),
        (0.6074, 0.8092),
        (0.6170, 0.8015),
        (0.6263, 0.7932),
        (0.6355, 0.7841),
        (0.6444, 0.7743),
        (0.6532, 0.7638),
        (0.6617, 0.7526),
        (0.6700, 0.7407),
        (0.6781, 0.7280),
        (0.6860, 0.7147),
        (0.6936, 0.7007),
        (0.7011, 0.6859),
        (0.7083, 0.6705),
        (0.7153, 0.6543),
        (0.7221, 0.6375),
        (0.7287, 0.6200),
        (0.7351, 0.6017),
        (0.7413, 0.5828),
        (0.7472, 0.5632),
        (0.7529, 0.5429),
        (0.7584, 0.5219),
        (0.7637, 0.5002),
        (0.7688, 0.4779),
        (0.7736, 0.4548),
        (0.7783, 0.4311),
        (0.7827, 0.4067),
        (0.7869, 0.3817),
        (0.7909, 0.3559),
        (0.7946, 0.3295),
        (0.7981, 0.3024),
        (0.8015, 0.2746),
        (0.8045, 0.2462),
        (0.8074, 0.2171),
        (0.8101, 0.1873),
        (0.8125, 0.1569),
        (0.8147, 0.1258),
        (0.8167, 0.0940),
        (0.8185, 0.0616),
        (0.8200, 0.0286),
    ]

    /// Running length along the line (0 … 1) at each point, so `point(at:)` matches `trim`.
    private static let lengths: [CGFloat] = {
        var total: CGFloat = 0
        var running: [CGFloat] = [0]
        for (a, b) in zip(points, points.dropFirst()) {
            total += hypot(b.0 - a.0, b.1 - a.1)
            running.append(total)
        }
        return running.map { $0 / max(total, 0.0001) }
    }()

    /// Where the drawing tip is at `fraction` of the line, in a square of `side` points.
    static func point(at fraction: CGFloat, side: CGFloat) -> CGPoint {
        let f = min(1, max(0, fraction))
        let index = max(1, lengths.firstIndex { $0 >= f } ?? lengths.count - 1)
        let a = points[index - 1], b = points[index]
        let span = max(lengths[index] - lengths[index - 1], 0.0001)
        let t = (f - lengths[index - 1]) / span
        return CGPoint(x: (a.0 + (b.0 - a.0) * t) * side, y: (a.1 + (b.1 - a.1) * t) * side)
    }

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let originX = rect.midX - side / 2
        let originY = rect.midY - side / 2
        var path = Path()
        for (index, point) in Self.points.enumerated() {
            let p = CGPoint(x: originX + point.0 * side, y: originY + point.1 * side)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }
}

/// The U logo, drawn only between `from` and `to` along the letter (0 = top of the left arm, 1 = top of the right arm).
/// A faint copy of the whole letter sits underneath, like an empty loading bar.
struct ULetterProgress: View {
    var from: CGFloat = 0
    var to: CGFloat
    var showsTrack = true
    /// Which colouring of the mark to draw (the Profile and splash follow the chosen app icon).
    var asset = "LogoMark"

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                if showsTrack {
                    Image(asset)
                        .resizable()
                        .scaledToFit()
                        .opacity(0.12)
                }
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .mask(
                        ULetterPath()
                            .trim(from: from, to: to)
                            .stroke(style: StrokeStyle(lineWidth: side * 0.3, lineCap: .round, lineJoin: .round))
                    )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}

// MARK: - Startup

/// Startup animation: the blade draws itself quickly from the short tip to the tall tip, with a
/// small glowing spark riding the tip. When it's done, a soft light sweeps once across the blade and
/// a faint glow breathes out behind it. Then the name appears (the same UMBRA as on Profile).
struct SplashView: View {
    let onFinished: () -> Void

    @AppStorage(AppIconPicker.storageKey) private var appIconID = AppIconPicker.currentID
    @State private var start = Date()
    @State private var showName = false

    private static let drawTime = 0.8
    private static let logoSize: CGFloat = 150

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()

            VStack(spacing: 18) {
                TimelineView(.animation(paused: AppModel.isUITesting)) { timeline in
                    let elapsed = AppModel.isUITesting ? 3 : timeline.date.timeIntervalSince(start) - 0.15
                    logo(elapsed: elapsed)
                }
                .frame(width: Self.logoSize, height: Self.logoSize)

                UmbraName()
                    .opacity(showName ? 1 : 0)
                    .offset(y: showName ? 0 : 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Umbra")
        .accessibilityIdentifier("splash")
        .task {
            start = Date()
            try? await Task.sleep(for: .milliseconds(150 + 700))
            withAnimation(.easeOut(duration: 0.5)) { showName = true }
            try? await Task.sleep(for: .milliseconds(AppModel.splashHoldMilliseconds))
            onFinished()
        }
    }

    @ViewBuilder
    private func logo(elapsed: Double) -> some View {
        let asset = "LogoMark-\(appIconID)"
        let drawn = CGFloat(UmbraLoader.ease(min(1, max(0, elapsed / Self.drawTime))))
        // After drawing: the sweep crosses in 0.7 s; the glow swells, then settles faint.
        let after = elapsed - Self.drawTime
        let sweep = min(1, max(0, after / 0.7))
        let glow = after < 0 ? 0 : min(1, after / 0.35) * (0.55 - 0.3 * min(1, max(0, (after - 0.35) / 0.8)))

        ZStack {
            // Soft halo behind the blade: a blurred copy of it, no hard edge.
            Image(asset).resizable().scaledToFit()
                .blur(radius: 18)
                .opacity(glow)

            ULetterProgress(to: drawn, asset: asset)

            // The spark at the drawing tip.
            if drawn > 0.01 && drawn < 0.999 {
                let tip = ULetterPath.point(at: drawn, side: Self.logoSize)
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.9), Theme.accent.opacity(0.5), .clear],
                                         center: .center, startRadius: 0, endRadius: 14))
                    .frame(width: 28, height: 28)
                    .position(tip)
                    .blendMode(.plusLighter)
            }

            // One soft light passing across the finished blade: the blade itself shines, like polished metal.
            // The light band moves inside a full-size box, and the whole box is cut to the blade's shape.
            if sweep > 0 && sweep < 1 {
                ZStack {
                    LinearGradient(colors: [.clear, .white.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.logoSize * 0.4, height: Self.logoSize * 1.6)
                        .rotationEffect(.degrees(18))
                        .offset(x: (sweep * 1.8 - 0.9) * Self.logoSize)
                }
                .frame(width: Self.logoSize, height: Self.logoSize)
                .clipped()
                .mask(Image(asset).resizable().scaledToFit().frame(width: Self.logoSize, height: Self.logoSize))
                .blendMode(.plusLighter)
            }
        }
        .frame(width: Self.logoSize, height: Self.logoSize)
    }
}

// MARK: - Loading

/// Loading indicator: the blade fills in from tip to tip, then empties in the same direction, and repeats.
struct UmbraLoader: View {
    var size: CGFloat = 44
    private let cycle = 2.4

    var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / cycle
            let filling = time < 0.5
            let phase = CGFloat(Self.ease(filling ? time * 2 : (time - 0.5) * 2))
            ULetterProgress(from: filling ? 0 : phase, to: filling ? phase : 1)
                .frame(width: size, height: size)
        }
        .accessibilityLabel("Loading")
    }

    static func ease(_ t: Double) -> Double {
        t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
    }
}

/// The name under the logo, the same everywhere: lowercase "umbra" in Comfortaa, close-set
/// letters, a little narrower than the blade so the logo stays the bigger of the two.
struct UmbraName: View {
    var size: CGFloat = 40

    var body: some View {
        Text("umbra")
            .font(.umbraName(size))
            .tracking(1)
            .foregroundStyle(Theme.paper)
            .accessibilityLabel("Umbra")
    }
}

/// The splash screen's shine, softer: each time the view appears, a light passes once across the
/// logo while a faint halo swells and settles. Used on Profile.
private struct LogoShine: ViewModifier {
    let asset: String
    let size: CGFloat
    @State private var sweep: CGFloat = 0
    @State private var glow: Double = 0

    func body(content: Content) -> some View {
        content
            .background {
                // Soft halo: a blurred copy of the logo, no hard edge.
                Image(asset).resizable().scaledToFit()
                    .frame(width: size, height: size)
                    .blur(radius: 16)
                    .opacity(glow)
            }
            .overlay {
                ZStack {
                    LinearGradient(colors: [.clear, .white.opacity(0.32), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: size * 0.4, height: size * 1.6)
                        .rotationEffect(.degrees(18))
                        .offset(x: (sweep * 1.8 - 0.9) * size)
                }
                .frame(width: size, height: size)
                .clipped()
                .mask(Image(asset).resizable().scaledToFit().frame(width: size, height: size))
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
            }
            .onAppear {
                guard !AppModel.isUITesting else { return }
                // Jump back to the start without animating (the light must not slide back across).
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) { sweep = 0; glow = 0 }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation(.easeInOut(duration: 0.8)) { sweep = 1 }
                    withAnimation(.easeOut(duration: 0.35)) { glow = 0.35 }
                    try? await Task.sleep(for: .milliseconds(400))
                    withAnimation(.easeInOut(duration: 0.9)) { glow = 0.12 }
                }
            }
    }
}

extension View {
    /// A soft one-time shine across a logo each time it appears.
    func logoShine(asset: String, size: CGFloat) -> some View {
        modifier(LogoShine(asset: asset, size: size))
    }
}
