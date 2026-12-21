import SwiftUI

/// A turning ring for "syncing". It turns with Core Animation, in the system's render server,
/// so it keeps a steady speed even while the app is busy saving what the band sends
/// (the SwiftUI version stuttered exactly then).
struct SyncSpinner: UIViewRepresentable {
    var color: Color = Theme.orange
    var lineWidth: CGFloat = 2
    /// Seconds per turn.
    var period: Double = 0.9

    func makeUIView(context: Context) -> SpinnerView {
        SpinnerView()
    }

    func updateUIView(_ view: SpinnerView, context: Context) {
        view.configure(color: UIColor(color), lineWidth: lineWidth, period: period,
                       still: context.environment.accessibilityReduceMotion || AppModel.isUITesting)
    }
}

final class SpinnerView: UIView {
    private let ring = CAShapeLayer()
    private var period = 0.9
    private var still = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        ring.fillColor = nil
        ring.lineCap = .round
        ring.strokeStart = 0
        ring.strokeEnd = 0.72
        layer.addSublayer(ring)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(color: UIColor, lineWidth: CGFloat, period: Double, still: Bool) {
        ring.strokeColor = color.cgColor
        ring.lineWidth = lineWidth
        let changed = period != self.period || still != self.still
        self.period = period
        self.still = still
        if changed { restart() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        ring.frame = bounds
        let inset = ring.lineWidth / 2
        ring.path = UIBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset)).cgPath
    }

    /// Animations are dropped when the app goes to the background; start again on coming back.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
        NotificationCenter.default.removeObserver(self)
        if window != nil {
            NotificationCenter.default.addObserver(self, selector: #selector(restart),
                                                   name: UIApplication.willEnterForegroundNotification, object: nil)
        }
    }

    @objc private func restart() {
        ring.removeAnimation(forKey: "turn")
        guard window != nil, !still else { return }
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        turn.toValue = 2 * Double.pi
        turn.duration = period
        turn.repeatCount = .infinity
        turn.isRemovedOnCompletion = false
        ring.add(turn, forKey: "turn")
    }
}
