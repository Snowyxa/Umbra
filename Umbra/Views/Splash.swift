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
    var image = Theme.logoMark()

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                if showsTrack {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .opacity(0.12)
                }
                Image(uiImage: image)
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
///
/// The blade and the name are animated with Core Animation, not a SwiftUI timeline: Core Animation runs in the
/// system's render server, so it stays smooth while the app loads your days behind the splash
/// (a timeline needs the busy main thread for every frame, which made the logo stick).
struct SplashView: View {
    let onFinished: () -> Void

    @AppStorage(AppIconPicker.storageKey) private var appIconID = AppIconPicker.currentID
    /// iOS always opens on the dark launch screen (it can't know your theme), so a lighter page fades in.
    @State private var pageShown = AppModel.skipsAnimations

    static let delay = 0.15
    static let drawTime = 0.8
    /// The name starts to appear just before the blade is finished.
    static let nameDelay = 0.85
    private static let logoSize: CGFloat = 150

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            Theme.ink.ignoresSafeArea().opacity(pageShown ? 1 : 0)

            VStack(spacing: 18) {
                SplashBlade(image: Theme.logoMark(appIconID: appIconID), side: Self.logoSize, animated: !AppModel.isUITesting)
                    .frame(width: Self.logoSize, height: Self.logoSize)

                SplashName(animated: !AppModel.isUITesting)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Umbra")
        .accessibilityIdentifier("splash")
        .onAppear { withAnimation(.easeOut(duration: 0.3)) { pageShown = true } }
        .task {
            try? await Task.sleep(for: .milliseconds(Int(Self.nameDelay * 1000) + AppModel.splashHoldMilliseconds))
            onFinished()
        }
    }
}

/// `UmbraName` for the splash. Core Animation, like the blade, so the two always keep the same time.
struct SplashName: UIViewRepresentable {
    var animated = true

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        let font = UIFont(name: "Comfortaa-Medium", size: UmbraName.defaultSize) ?? .systemFont(ofSize: UmbraName.defaultSize, weight: .medium)
        label.attributedText = NSAttributedString(string: "umbra", attributes: [
            .font: UIFontMetrics(forTextStyle: .body).scaledFont(for: font),
            .kern: 1,
            .foregroundColor: UIColor(Theme.paper)
        ])
        guard animated else { return label }

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = 8
        rise.toValue = 0
        for animation in [fade, rise] {
            animation.duration = 0.5
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            label.layer.play(animation, at: SplashView.nameDelay)
        }
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {}
}

private extension CALayer {
    /// Plays `animation` `offset` seconds after the layer is on screen, holding its first frame until then.
    func play(_ animation: CAPropertyAnimation, at offset: Double) {
        animation.beginTime = offset
        animation.fillMode = .both
        let group = CAAnimationGroup()
        group.animations = [animation]
        group.duration = offset + animation.duration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        add(group, forKey: animation.keyPath)
    }
}

/// The splash blade as Core Animation layers (see `SplashView`).
struct SplashBlade: UIViewRepresentable {
    let image: UIImage
    let side: CGFloat
    var animated = true

    func makeUIView(context: Context) -> SplashBladeView {
        let view = SplashBladeView(image: image.cgImage, side: side)
        view.play(animated: animated)
        return view
    }

    func updateUIView(_ view: SplashBladeView, context: Context) {}
}

final class SplashBladeView: UIView {
    private let side: CGFloat
    private let glow = CALayer()
    private let track = CALayer()
    private let blade = CALayer()
    private let drawMask = CAShapeLayer()
    private let spark = CAGradientLayer()
    private let shine = CALayer()
    private let shineBand = CAGradientLayer()

    init(image: CGImage?, side: CGFloat) {
        self.side = side
        super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        isUserInteractionEnabled = false
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        let scale = UIScreen.main.scale

        func imageLayer(_ layer: CALayer) {
            layer.frame = box
            layer.contents = image
            layer.contentsGravity = .resizeAspect
            layer.contentsScale = scale
        }

        // Soft halo: the blade's own shadow, no hard edge. Hidden until the blade is drawn.
        imageLayer(glow)
        glow.shadowColor = UIColor(Theme.accent).cgColor
        glow.shadowRadius = 18
        glow.shadowOpacity = 1
        glow.shadowOffset = .zero
        glow.opacity = 0
        glow.shouldRasterize = true
        glow.rasterizationScale = scale

        imageLayer(track)
        track.opacity = 0.12

        imageLayer(blade)
        drawMask.frame = box
        drawMask.path = ULetterPath().path(in: box).cgPath
        drawMask.fillColor = nil
        drawMask.strokeColor = UIColor.black.cgColor
        drawMask.lineWidth = side * 0.3
        drawMask.lineCap = .round
        drawMask.lineJoin = .round
        drawMask.contentsScale = scale
        drawMask.strokeEnd = 0
        blade.mask = drawMask

        // The spark at the drawing tip.
        spark.type = .radial
        spark.colors = [UIColor.white.withAlphaComponent(0.9).cgColor,
                        UIColor(Theme.accent).withAlphaComponent(0.5).cgColor,
                        UIColor.clear.cgColor]
        spark.startPoint = CGPoint(x: 0.5, y: 0.5)
        spark.endPoint = CGPoint(x: 1, y: 1)
        spark.bounds = CGRect(x: 0, y: 0, width: 28, height: 28)
        spark.position = ULetterPath.point(at: 0, side: side)
        spark.contentsScale = scale
        spark.opacity = 0

        // One soft light passing across the finished blade, cut to the blade's shape.
        shine.frame = box
        let shineMask = CALayer()
        imageLayer(shineMask)
        shine.mask = shineMask
        shineBand.colors = [UIColor.clear.cgColor, UIColor.white.withAlphaComponent(0.5).cgColor, UIColor.clear.cgColor]
        shineBand.startPoint = CGPoint(x: 0, y: 0.5)
        shineBand.endPoint = CGPoint(x: 1, y: 0.5)
        shineBand.bounds = CGRect(x: 0, y: 0, width: side * 0.4, height: side * 1.6)
        shineBand.position = CGPoint(x: -side, y: side / 2)
        shineBand.setAffineTransform(CGAffineTransform(rotationAngle: 18 * .pi / 180))
        shineBand.contentsScale = scale
        shine.addSublayer(shineBand)

        for sub in [glow, track, blade, spark, shine] { layer.addSublayer(sub) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize { CGSize(width: side, height: side) }

    /// Starts when the layers reach the screen (each step is timed from then, not from now, so a
    /// busy first frame can't skip part of the drawing).
    func play(animated: Bool) {
        let draw = SplashView.delay, drawEnd = SplashView.delay + SplashView.drawTime
        // Final state, kept after the animations end.
        drawMask.strokeEnd = 1
        glow.opacity = 0.25
        guard animated else { return }

        let stroke = CABasicAnimation(keyPath: "strokeEnd")
        stroke.fromValue = 0
        stroke.toValue = 1
        stroke.duration = SplashView.drawTime
        stroke.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0, 0.55, 1)
        drawMask.play(stroke, at: draw)

        let ride = CAKeyframeAnimation(keyPath: "position")
        ride.path = drawMask.path
        ride.calculationMode = .paced
        ride.duration = SplashView.drawTime
        ride.timingFunction = stroke.timingFunction
        spark.play(ride, at: draw)

        let sparkFade = CAKeyframeAnimation(keyPath: "opacity")
        sparkFade.values = [0, 1, 1, 0]
        sparkFade.keyTimes = [0, 0.06, 0.9, 1]
        sparkFade.duration = SplashView.drawTime
        spark.play(sparkFade, at: draw)

        // The glow swells, then settles faint.
        let swell = CAKeyframeAnimation(keyPath: "opacity")
        swell.values = [0, 0.55, 0.25]
        swell.keyTimes = [0, 0.3, 1]
        swell.duration = 1.15
        glow.play(swell, at: drawEnd)

        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = -0.4 * side
        sweep.toValue = 1.4 * side
        sweep.duration = 0.7
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        shineBand.play(sweep, at: drawEnd)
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
    static let defaultSize: CGFloat = 40
    var size: CGFloat = Self.defaultSize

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
    let image: UIImage
    let size: CGFloat
    @State private var sweep: CGFloat = 0
    @State private var glow: Double = 0

    func body(content: Content) -> some View {
        content
            .background {
                // Soft halo: a blurred copy of the logo, no hard edge.
                Image(uiImage: image).resizable().scaledToFit()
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
                .mask(Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size))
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
    func logoShine(image: UIImage, size: CGFloat) -> some View {
        modifier(LogoShine(image: image, size: size))
    }
}
