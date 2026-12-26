import SwiftUI

/// The mark and the name in the Orbit header, in the shape and size `MarkView` gives them.
/// The orange dot circles the ring, and as it passes the name a light runs along it.
///
/// Core Animation runs it, for the reason `HeartbeatLine` gives, and with Reduce Motion
/// too: it is small, slow and stays in its place.
struct BrandView: NSViewRepresentable {
    let isDark: Bool
    /// One colour for the whole of it, on the LCD ground; nil for its own.
    let ink: NSColor?
    let animates: Bool

    func makeNSView(context: Context) -> BrandNSView { BrandNSView() }
    func updateNSView(_ view: BrandNSView, context: Context) {
        view.ink = ink
        view.isDark = isDark
        view.animates = animates
    }
}

final class BrandNSView: NSView {
    private static let mark: CGFloat = 17, gap: CGFloat = 8, turn: TimeInterval = 7
    private static let name = NSAttributedString(string: "IthiriBar", attributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.black,
    ])
    private static let size: CGSize = {
        let text = name.size()
        return CGSize(width: ceil(mark + gap + text.width), height: ceil(max(mark, text.height)))
    }()

    private let orbit = CALayer(), ring = CAGradientLayer(), satellite = CALayer(), core = CALayer()
    private let word = CAGradientLayer(), shine = CAGradientLayer(), letters = CATextLayer()

    var animates = true { didSet { if animates != oldValue { run() } } }
    var isDark = true { didSet { if isDark != oldValue { paint() } } }
    var ink: NSColor? { didSet { if ink != oldValue { paint() } } }

    init() {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        wantsLayer = true
        let side = Self.mark, line = side * 0.15, radius = (side - line) / 2 - line / 2
        let box = CGRect(x: 0, y: (bounds.height - side) / 2, width: side, height: side)
        let center = CGPoint(x: side / 2, y: side / 2)

        orbit.frame = box
        ring.frame = CGRect(origin: .zero, size: box.size)
        ring.type = .conic
        ring.startPoint = CGPoint(x: 0.5, y: 0.5)
        ring.endPoint = CGPoint(x: 0.5, y: 1)
        let arc = CGMutablePath()
        arc.addArc(center: center, radius: radius, startAngle: .pi / 2, endAngle: .pi / 2 - 0.68 * 2 * .pi, clockwise: true)
        let stroke = CAShapeLayer()
        stroke.path = arc
        stroke.fillColor = nil
        stroke.strokeColor = .black
        stroke.lineWidth = line
        stroke.lineCap = .round
        ring.mask = stroke
        orbit.addSublayer(ring)

        // 58 degrees before the top, where the open part of the ring is.
        dot(satellite, line * 1.7, at: CGPoint(x: center.x - sin(58 * .pi / 180) * radius,
                                               y: center.y + cos(58 * .pi / 180) * radius))
        orbit.addSublayer(satellite)
        layer?.addSublayer(orbit)
        dot(core, side * 0.22, at: CGPoint(x: box.midX, y: box.midY))
        layer?.addSublayer(core)

        let text = Self.name.size()
        word.frame = CGRect(x: side + Self.gap, y: (bounds.height - text.height) / 2, width: ceil(text.width), height: text.height)
        word.startPoint = CGPoint(x: 0, y: 0.5)
        word.endPoint = CGPoint(x: 1, y: 0.5)
        letters.frame = CGRect(origin: .zero, size: word.bounds.size)
        letters.string = Self.name
        word.mask = letters
        // Waits before the first letter; the animation carries it past the last.
        shine.frame = CGRect(x: -30, y: 0, width: 30, height: text.height)
        shine.startPoint = CGPoint(x: 0, y: 0.5)
        shine.endPoint = CGPoint(x: 1, y: 0.5)
        word.addSublayer(shine)
        layer?.addSublayer(word)

        paint()
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue("IthiriBar")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { Self.size }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        run()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        letters.contentsScale = window?.backingScaleFactor ?? 2
    }

    private func dot(_ layer: CALayer, _ width: CGFloat, at center: CGPoint) {
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: width)
        layer.cornerRadius = width / 2
        layer.position = center
    }

    private func paint() {
        func color(_ dark: Int, _ light: Int) -> CGColor {
            if let ink { return ink.cgColor }
            let hex = isDark ? dark : light
            return CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        let flow = [color(0xA79BFF, 0x5B45D6), color(0x5FB4FF, 0x0F62C4), color(0x4FE3CF, 0x00746A)]
        // A conic gradient runs against the clock and the ring with it; the open part comes first.
        ring.colors = Array(flow.reversed())
        ring.locations = [0.32, 0.66, 1]
        word.colors = flow
        core.backgroundColor = color(0xFFFFFF, 0x1B1D26)
        satellite.backgroundColor = color(0xFF9D5C, 0xC8500A)
        let light = NSColor.white.withAlphaComponent(isDark ? 0.9 : 0.5)
        shine.colors = [NSColor.clear.cgColor, light.cgColor, NSColor.clear.cgColor]
    }

    private func run() {
        guard animates, window != nil else {
            for layer in [orbit, shine] { layer.removeAnimation(forKey: "run") }
            return
        }
        let circle = CABasicAnimation(keyPath: "transform.rotation.z")
        circle.fromValue = 0
        circle.toValue = -2 * Double.pi
        let pass = CAKeyframeAnimation(keyPath: "position.x")
        // The dot is beside the name 148 degrees into its turn.
        pass.keyTimes = [0, 0.38, 0.58, 1]
        pass.values = [-15, -15, word.bounds.width + 15, word.bounds.width + 15]
        for (layer, animation) in [(orbit, circle), (shine, pass)] as [(CALayer, CAPropertyAnimation)] {
            animation.duration = Self.turn
            animation.repeatCount = .infinity
            animation.isRemovedOnCompletion = false
            layer.add(animation, forKey: "run")
        }
    }
}
