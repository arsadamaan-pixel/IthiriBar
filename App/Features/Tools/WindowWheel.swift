import AppKit
import IthiriBarKit

/// The wheel at the pointer and the outline of where the window will go. Both let every click
/// through, and are gone as soon as the key is let go.
final class WindowWheel {
    private var wheel: NSPanel?
    private var outline: NSPanel?
    static let side: CGFloat = 132

    func show(at point: CGPoint, _ action: WindowAction?) {
        if wheel == nil { wheel = Self.panel(WheelView(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side)), level: 3) }
        (wheel?.contentView as? WheelView)?.action = action
        wheel?.setFrame(NSRect(x: point.x - Self.side / 2, y: point.y - Self.side / 2, width: Self.side, height: Self.side), display: true)
        wheel?.orderFrontRegardless()
    }

    func outline(_ frame: CGRect?) {
        guard let frame else { outline?.orderOut(nil); outline = nil; return }
        if outline == nil { outline = Self.panel(OutlineView(), level: 2) }
        outline?.setFrame(frame.insetBy(dx: 5, dy: 5), display: true)
        outline?.orderFrontRegardless()
    }

    func hide() {
        wheel?.orderOut(nil)
        wheel = nil
        outline(nil)
    }

    private static func panel(_ view: NSView, level: Int) -> NSPanel {
        let panel = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + level)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.contentView = view
        return panel
    }
}

/// Eight parts in the logo's colours; the chosen one is lit, with its picture in the middle.
final class WheelView: NSView {
    var action: WindowAction? { didSet { if action != oldValue { needsDisplay = true } } }

    static let violet = NSColor(srgbRed: 0.545, green: 0.427, blue: 1, alpha: 1)
    static let teal = NSColor(srgbRed: 0.176, green: 0.831, blue: 0.749, alpha: 1)

    override func draw(_ dirtyRect: NSRect) {
        let middle = NSPoint(x: bounds.midX, y: bounds.midY), radius = bounds.width / 2 - 14
        NSColor.black.withAlphaComponent(0.82).setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
        for (index, part) in WindowAction.wheel.enumerated() {
            // AppKit's angles go the other way round.
            let angle = -CGFloat(index) * 45
            let arc = NSBezierPath()
            arc.appendArc(withCenter: middle, radius: radius, startAngle: angle - 19, endAngle: angle + 19)
            arc.lineWidth = part == action ? 15 : 9
            arc.lineCapStyle = .round
            (part == action ? Self.teal : Self.violet.withAlphaComponent(0.38)).setStroke()
            arc.stroke()
        }
        guard let image = NSImage(systemSymbolName: action?.symbol ?? "macwindow", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 26, weight: .regular).applying(.init(paletteColors: [action == nil ? .white.withAlphaComponent(0.5) : .white]))) else { return }
        image.draw(in: NSRect(x: middle.x - image.size.width / 2, y: middle.y - image.size.height / 2, width: image.size.width, height: image.size.height))
    }
}

private final class OutlineView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 14, yRadius: 14)
        WheelView.violet.withAlphaComponent(0.16).setFill()
        shape.fill()
        shape.lineWidth = 3
        WheelView.teal.withAlphaComponent(0.9).setStroke()
        shape.stroke()
    }
}
