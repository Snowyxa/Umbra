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

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                if showsTrack {
                    Image("LogoMark")
                        .resizable()
                        .scaledToFit()
                        .opacity(0.12)
                }
                Image("LogoMark")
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

/// Startup animation: the blade draws itself from the short tip, down through the shadow, up to the tall tip.
/// Then the name appears and the app fades in.
struct SplashView: View {
    let onFinished: () -> Void

    @State private var drawn: CGFloat = 0
    @State private var showName = false

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()

            VStack(spacing: 34) {
                ULetterProgress(to: drawn)
                    .frame(width: 128, height: 128)

                Image("Wordmark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190)
                    .opacity(showName ? 1 : 0)
                    .offset(y: showName ? 0 : 10)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Umbra")
        .accessibilityIdentifier("splash")
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.easeInOut(duration: 1.2)) { drawn = 1 }
            try? await Task.sleep(for: .milliseconds(1000))
            withAnimation(.easeOut(duration: 0.6)) { showName = true }
            try? await Task.sleep(for: .milliseconds(AppModel.splashHoldMilliseconds))
            onFinished()
        }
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
