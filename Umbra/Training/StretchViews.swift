import SwiftUI
import UIKit
import UmbraKit

/// A routine before you start: what's in it and how long it takes.
struct RoutineDetailView: View {
    let routine: StretchRoutine
    @Environment(\.dismiss) private var dismiss
    @State private var playing = false

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "STRETCH") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let first = routine.stretches.first {
                            FigureView(first, moves: true)
                                .frame(maxWidth: .infinity)
                                .frame(height: 190)
                                .padding(.bottom, 8)
                        }
                        Text(routine.title)
                            .font(.umbraWide(26))
                            .foregroundStyle(Theme.paper)
                        Text("\(routine.subtitle) · \(routine.lengthText)")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                        Text(routine.areas.prefix(5).map(\.title).joined(separator: " · "))
                            .font(.umbraWide(12, .semibold))
                            .foregroundStyle(Theme.accent)
                        Button { playing = true } label: {
                            Label("Start", systemImage: "play.fill")
                                .font(.umbraWide(16, .semibold))
                                .foregroundStyle(Theme.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(Theme.accent, in: Capsule())
                        }
                        .padding(.top, 10)
                        .accessibilityIdentifier("startRoutine")
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(routine.stretches.enumerated()), id: \.offset) { index, stretch in
                            StretchRow(stretch: stretch)
                            if index < routine.stretches.count - 1 { RowDivider() }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .fullScreenCover(isPresented: $playing) {
            StretchPlayerView(routine: routine)
        }
    }
}

/// One stretch in a list; tap to see it move and read how, why and the caution.
struct StretchRow: View {
    let stretch: Stretch
    @State private var open = false

    var body: some View {
        Button { withAnimation(.snappy) { open.toggle() } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    if !open {
                        FigureView(stretch)
                            .frame(width: 64, height: 64)
                            .transition(.opacity)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stretch.name)
                            .font(.umbraWide(15, .semibold))
                            .foregroundStyle(Theme.paper)
                        Text("\(stretch.seconds) s\(stretch.perSide ? " each side" : "")\(stretch.isDynamic ? " · moving" : "")")
                            .font(.umbraWide(13, .medium))
                            .foregroundStyle(Theme.mist)
                    }
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.mist.opacity(0.6))
                }
                if open {
                    VStack(alignment: .leading, spacing: 14) {
                        FigureView(stretch, moves: true)
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                        StretchInfo(stretch: stretch)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// How, why, careful: the three lines every stretch has.
struct StretchInfo: View {
    let stretch: Stretch

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            line("HOW", stretch.how, Theme.paper)
            line("WHY", stretch.benefit, Theme.paper)
            line("CAREFUL", stretch.caution, Theme.mist)
        }
    }

    private func line(_ label: String, _ text: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.umbraWide(10))
                .tracking(1.4)
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.umbraWide(14, .medium))
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Plays a routine: get ready, hold with a ring counting down, switch sides, next stretch.
/// Pausing stops the clock completely, so you never lose your change-over time.
struct StretchPlayerView: View {
    let routine: StretchRoutine
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var clock: RoutineClock
    @State private var banked = 0.0
    @State private var resumedAt: Date? = Date()
    @State private var startedAt = Date()
    @State private var finished = false
    @State private var lastPhase: RoutineClock.Phase?

    init(routine: StretchRoutine) {
        self.routine = routine
        _clock = State(initialValue: RoutineClock(routine: routine))
    }

    private func elapsed(at date: Date) -> Double {
        banked + (resumedAt.map { date.timeIntervalSince($0) } ?? 0)
    }

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            if finished {
                doneView
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: resumedAt == nil || AppModel.isUITesting)) { timeline in
                    let state = clock.state(at: elapsed(at: timeline.date))
                    player(state)
                        .onChange(of: state.phase) { _, phase in changed(to: phase) }
                }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ViewBuilder
    private func player(_ state: (phase: RoutineClock.Phase, remaining: Double, progress: Double)) -> some View {
        let index: Int = {
            switch state.phase {
            case .getReady(let step), .hold(let step): return step
            case .finished: return max(0, clock.steps.count - 1)
            }
        }()
        let step = clock.steps[min(index, clock.steps.count - 1)]
        let holding: Bool = { if case .hold = state.phase { return true }; return false }()

        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.mist)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Stop")
                .accessibilityIdentifier("closePlayer")
                Spacer()
                Text("\(index + 1) / \(clock.steps.count)")
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.mist)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 12)

            // Thin progress line through the whole routine.
            GeometryReader { geometry in
                let total = clock.totalSeconds
                let done = min(1, max(0, (clock.start(of: index) + (holding ? Double(clock.transition) + Double(step.seconds) * state.progress
                                                                         : Double(clock.transition) * state.progress)) / max(1, total)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline)
                    Capsule().fill(Theme.accent).frame(width: geometry.size.width * done)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 24)

            Spacer()

            Text(holding ? (step.side?.rawValue.uppercased() ?? "HOLD") : "GET READY")
                .font(.umbraWide(13))
                .tracking(1.8)
                .foregroundStyle(holding ? Theme.accent : Theme.mist)
                .accessibilityIdentifier("playerPhase")

            ZStack {
                Circle().stroke(Theme.hairline, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: holding ? 1 - state.progress : state.progress)
                    .stroke(holding ? Theme.accent : Theme.mist, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 4) {
                    FigureView(step.stretch, moves: true, mirrored: step.side == .right)
                        .frame(width: 168, height: 168)
                        .id(index)
                    Text("\(Int(state.remaining.rounded(.up)))")
                        .font(.umbraNumber(34))
                        .foregroundStyle(Theme.paper)
                        .monospacedDigit()
                }
            }
            .frame(width: 270, height: 270)
            .padding(.vertical, 22)

            Text(step.stretch.name)
                .font(.umbraWide(22))
                .foregroundStyle(Theme.paper)
                .multilineTextAlignment(.center)
            Text(step.stretch.how)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 32)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            HStack(spacing: 44) {
                Button { jump(to: index - 1) } label: { control("backward.end.fill", 22) }
                    .disabled(index == 0)
                    .accessibilityLabel("Previous stretch")
                Button(action: togglePause) {
                    control(resumedAt == nil ? "play.fill" : "pause.fill", 30)
                        .frame(width: 72, height: 72)
                        .background(Theme.cardRaised, in: Circle())
                }
                .accessibilityLabel(resumedAt == nil ? "Play" : "Pause")
                .accessibilityIdentifier("playPause")
                Button { jump(to: index + 1) } label: { control("forward.end.fill", 22) }
                    .accessibilityLabel("Next stretch")
                    .accessibilityIdentifier("nextStretch")
            }
            .padding(.bottom, 30)
        }
    }

    private func control(_ symbol: String, _ size: CGFloat) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size))
            .foregroundStyle(Theme.paper)
            .frame(width: 44, height: 44)
    }

    private var doneView: some View {
        VStack(spacing: 18) {
            Spacer()
            HappyAvatar()
            Text("Nice work")
                .font(.umbraWide(26))
                .foregroundStyle(Theme.paper)
            Text("\(routine.title) done. Bend-O-Meter: \(model.bend.score) of 100. Streak: \(model.stretchStreak) day\(model.stretchStreak == 1 ? "" : "s").")
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .multilineTextAlignment(.center)
            Spacer()
            Button { dismiss() } label: {
                Text("Close")
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.accent, in: Capsule())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .accessibilityIdentifier("closeDone")
        }
        .padding(.horizontal, 20)
    }

    private func togglePause() {
        if let resumedAt {
            banked += Date().timeIntervalSince(resumedAt)
            self.resumedAt = nil
        } else {
            resumedAt = Date()
        }
    }

    private func jump(to step: Int) {
        guard step >= 0 else { return }
        if step >= clock.steps.count {
            finish()
            return
        }
        banked = clock.start(of: step)
        if resumedAt != nil { resumedAt = Date() }
    }

    /// A soft tap when it's time to hold, switch sides or move on.
    private func changed(to phase: RoutineClock.Phase) {
        guard phase != lastPhase else { return }
        lastPhase = phase
        switch phase {
        case .hold:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .getReady:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .finished:
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        model.finishRoutine(routine, startedAt: startedAt)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.snappy) { finished = true }
    }
}

/// Your picture jumps for joy a few times, then sits still.
struct HappyAvatar: View {
    private struct Move { var y = 0.0, stretch = 1.0, turn = 0.0 }

    var body: some View {
        if AppModel.isUITesting {
            AvatarPicture().frame(width: 110, height: 110)
        } else {
            KeyframeAnimator(initialValue: Move(), repeating: false) { move in
                AvatarPicture()
                    .frame(width: 110, height: 110)
                    .scaleEffect(x: 2 - move.stretch, y: move.stretch, anchor: .bottom)
                    .rotationEffect(.degrees(move.turn))
                    .offset(y: move.y)
            } keyframes: { _ in
                KeyframeTrack(\.y) {
                    SpringKeyframe(-46, duration: 0.3, spring: .snappy)
                    SpringKeyframe(0, duration: 0.32, spring: .bouncy)
                    SpringKeyframe(-46, duration: 0.3, spring: .snappy)
                    SpringKeyframe(0, duration: 0.32, spring: .bouncy)
                    SpringKeyframe(-46, duration: 0.3, spring: .snappy)
                    SpringKeyframe(0, duration: 0.32, spring: .bouncy)
                }
                KeyframeTrack(\.stretch) {
                    CubicKeyframe(1.12, duration: 0.2)
                    CubicKeyframe(0.88, duration: 0.32)
                    CubicKeyframe(1, duration: 0.1)
                    CubicKeyframe(1.12, duration: 0.2)
                    CubicKeyframe(0.88, duration: 0.32)
                    CubicKeyframe(1, duration: 0.1)
                    CubicKeyframe(1.12, duration: 0.2)
                    CubicKeyframe(0.88, duration: 0.32)
                    CubicKeyframe(1, duration: 0.1)
                }
                KeyframeTrack(\.turn) {
                    CubicKeyframe(-9, duration: 0.3)
                    CubicKeyframe(9, duration: 0.62)
                    CubicKeyframe(0, duration: 0.62)
                }
            }
        }
    }
}

/// Every stretch, by body part.
struct StretchLibraryView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "STRETCHES") { dismiss() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(BodyArea.allCases, id: \.self) { area in
                        let stretches = StretchLibrary.all.filter { $0.areas.first == area }
                        if !stretches.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                TrainingTitle(area.title.uppercased())
                                ForEach(stretches) { stretch in
                                    StretchRow(stretch: stretch)
                                    RowDivider()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

/// The page header with a back arrow, like Profile.
struct BackBar: View {
    let title: String
    let back: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(.umbraWide(14))
                .tracking(1.6)
                .foregroundStyle(Theme.paper)
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("back")
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }
}
