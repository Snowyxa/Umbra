import SwiftUI

// MARK: - The U as a path

/// The centre line of the U in the LogoMark image: down the left arm, around the curve,
/// up the right arm. Measured from the 461 × 461 logo artwork.
struct ULetterPath: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let originX = rect.midX - side / 2
        let originY = rect.midY - side / 2
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: originX + x / 461 * side, y: originY + y / 461 * side)
        }

        var path = Path()
        path.move(to: point(95.5, 0))
        path.addLine(to: point(95.5, 280))
        let steps = 48
        for step in 1...steps {
            let angle = Double.pi - Double.pi * Double(step) / Double(steps)
            path.addLine(to: point(233 + 137.5 * cos(angle), 280 + 135 * sin(angle)))
        }
        path.addLine(to: point(370.5, 0))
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
                            .stroke(style: StrokeStyle(lineWidth: side * 0.22, lineCap: .butt, lineJoin: .round))
                    )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}

// MARK: - Startup

/// Startup animation: the U draws itself from the left arm, around the curve, up the right arm.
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

/// Loading indicator: the U fills in from left to right, then empties in the same direction, and repeats.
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
