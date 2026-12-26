import SwiftUI

/// A heart monitor's line: one sweep, with one beat in it, for each read of the sessions
/// that has really happened. Should the reads stop, the line goes flat.
///
/// Core Animation runs it: the same line drawn by SwiftUI at 30 frames a second kept a
/// third of a processor core busy. It runs with Reduce Motion too: it is tiny, and nothing
/// travels across the panel.
struct HeartbeatLine: NSViewRepresentable {
    let readAt: Date
    let sweep: TimeInterval
    let animates: Bool
    let color: NSColor

    func makeNSView(context: Context) -> HeartbeatView { HeartbeatView() }

    func updateNSView(_ view: HeartbeatView, context: Context) {
        view.color = color
        view.animates = animates
        view.beat(at: readAt, sweep: sweep)
    }
}

final class HeartbeatView: NSView {
    static let size = CGSize(width: 72, height: 18)

    /// The beat: how far along the sweep, and how high (1 up, -1 down).
    private static let points: [CGPoint] = [
        (0, 0), (0.28, 0), (0.34, 0.22), (0.40, 0), (0.45, -0.22), (0.51, 1), (0.57, -0.75), (0.62, 0),
        (0.70, 0.3), (0.78, 0), (1, 0),
    ].map { CGPoint(x: 3 + $0.0 * (size.width - 6), y: size.height / 2 + $0.1 * (size.height / 2 - 2)) }

    private let faint = CAShapeLayer(), bright = CAShapeLayer(), trail = CALayer(), tip = CALayer()
    private var readAt: Date?
    /// When off, the line stands whole and still, and still goes flat if the reads stop.
    var animates = true {
        didSet { if !animates { for layer in [trail, tip] { layer.removeAnimation(forKey: "sweep") } } }
    }
    private var goingFlat: Task<Void, Never>?

    var color = NSColor.green {
        didSet {
            guard color != oldValue else { return }
            faint.strokeColor = color.withAlphaComponent(0.2).cgColor
            bright.strokeColor = color.cgColor
            tip.backgroundColor = color.cgColor
            tip.shadowColor = color.cgColor
        }
    }

    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        wantsLayer = true
        for line in [faint, bright] {
            line.frame = bounds
            line.fillColor = nil
            line.lineWidth = 1.4
            line.lineJoin = .round
            line.lineCap = .round
            layer?.addSublayer(line)
        }
        // Brightest at the tip, fading back to a full sweep ago: twice, since what lies
        // ahead of the tip is the end of the sweep before.
        trail.frame = bounds
        for turn in 0..<2 {
            let fade = CAGradientLayer()
            fade.frame = bounds.offsetBy(dx: CGFloat(turn) * bounds.width, dy: 0)
            fade.startPoint = CGPoint(x: 0, y: 0.5)
            fade.endPoint = CGPoint(x: 1, y: 0.5)
            fade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor]
            fade.locations = [0.2, 1]
            trail.addSublayer(fade)
        }
        bright.mask = trail
        tip.bounds = CGRect(x: 0, y: 0, width: 3.5, height: 3.5)
        tip.cornerRadius = 1.75
        tip.position = Self.points.last!
        tip.shadowOpacity = 0.9
        tip.shadowRadius = 2.5
        tip.shadowOffset = .zero
        layer?.addSublayer(tip)
        draw(isFlat: false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { Self.size }

    func beat(at date: Date, sweep: TimeInterval) {
        guard date != readAt else { return }
        readAt = date
        draw(isFlat: false)

        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = -bounds.width / 2
        slide.toValue = bounds.width / 2
        let run = CAKeyframeAnimation(keyPath: "position")
        run.values = Self.points.map { NSValue(point: $0) }
        run.keyTimes = Self.points.map { NSNumber(value: ($0.x - 3) / (Self.size.width - 6)) }
        for (layer, animation) in [(trail, slide), (tip, run)] as [(CALayer, CAAnimation)] where animates {
            animation.duration = sweep
            layer.add(animation, forKey: "sweep")
        }

        goingFlat?.cancel()
        goingFlat = Task { [weak self] in
            try? await Task.sleep(for: .seconds(sweep * 4))
            if !Task.isCancelled { self?.draw(isFlat: true) }
        }
    }

    private func draw(isFlat: Bool) {
        let path = CGMutablePath()
        path.addLines(between: Self.points.map { isFlat ? CGPoint(x: $0.x, y: bounds.midY) : $0 })
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        faint.path = path
        bright.path = path
        bright.isHidden = isFlat
        tip.isHidden = isFlat
        CATransaction.commit()
    }
}
