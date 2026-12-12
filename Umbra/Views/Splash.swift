import SwiftUI

/// Startup animation: the U rises out of the dark, its violet glow wakes up, then the name appears.
struct SplashView: View {
    let onFinished: () -> Void

    @State private var showMark = false
    @State private var glow = false
    @State private var showName = false

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()

            VStack(spacing: 34) {
                ZStack {
                    VioletGlow()
                        .frame(width: 320, height: 320)
                        .offset(y: -36)
                        .scaleEffect(glow ? 1 : 0.35)
                        .opacity(glow ? 1 : 0)

                    Image("LogoMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 128, height: 128)
                        .opacity(showMark ? 1 : 0)
                        .scaleEffect(showMark ? 1 : 0.9)
                        .blur(radius: showMark ? 0 : 8)
                }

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
            withAnimation(.easeOut(duration: 0.7)) { showMark = true }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeInOut(duration: 0.9)) { glow = true }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeOut(duration: 0.6)) { showName = true }
            try? await Task.sleep(for: .milliseconds(AppModel.splashHoldMilliseconds))
            onFinished()
        }
    }
}

/// A small pulsing U for anything that is loading or searching.
struct UmbraLoader: View {
    var size: CGFloat = 44
    @State private var pulse = false

    var body: some View {
        ZStack {
            VioletGlow()
                .frame(width: size * 2.2, height: size * 2.2)
                .offset(y: -size * 0.2)
                .scaleEffect(pulse ? 1 : 0.6)
                .opacity(pulse ? 1 : 0.3)
            Image("LogoMark")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .opacity(pulse ? 1 : 0.65)
        }
        .frame(width: size * 1.4, height: size * 1.4)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .accessibilityLabel("Loading")
    }
}

/// Soft violet light, strongest in the middle, fading to nothing at its edge.
struct VioletGlow: View {
    var body: some View {
        GeometryReader { geometry in
            let radius = min(geometry.size.width, geometry.size.height) / 2
            Circle()
                .fill(RadialGradient(
                    colors: [Theme.violet.opacity(0.38), Theme.violet.opacity(0.08), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: radius
                ))
        }
    }
}
