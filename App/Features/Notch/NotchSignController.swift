import AppKit
import IthiriBarKit

/// The live sign beside the closed notch: an agent's two limits, a running session, or the
/// minutes left before a meeting. A window of its own that lets every click through.
final class NotchSignController {
    struct Figure: Equatable {
        let name: String
        let value: String
        let detail: String
        let color: NSColor
    }

    enum Content: Equatable {
        case agent(Agent, left: Figure, right: Figure)
        case meeting(String)
    }

    static let side: CGFloat = 84
    private var panel: NSPanel?
    private var view: SignView?

    /// Shows `content` at `notch`, or takes the sign away. Nothing is drawn when it is the same.
    func show(_ content: Content?, at notch: CGRect?) {
        guard let content, let notch else {
            panel?.orderOut(nil)
            panel = nil
            view = nil
            return
        }
        let frame = notch.insetBy(dx: -Self.side, dy: 0)
        if panel == nil {
            let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            let view = SignView(frame: CGRect(origin: .zero, size: frame.size))
            panel.contentView = view
            self.panel = panel
            self.view = view
        }
        panel?.setFrame(frame, display: false)
        view?.show(content)
        panel?.orderFrontRegardless()
    }
}

/// Drawn once per change, and the change is one soft fade that Core Animation runs.
final class SignView: NSView {
    private var content: NotchSignController.Content?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ next: NotchSignController.Content) {
        guard next != content else { return }
        if content != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.4
            layer?.add(fade, forKey: "turn")
        }
        content = next
        needsDisplay = true
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(words(next))
    }

    private func words(_ content: NotchSignController.Content) -> String {
        switch content {
        case .agent(let agent, let left, let right):
            "\(agent.title). \([left, right].map { "\($0.name) \($0.value), \($0.detail)".trimmingCharacters(in: .whitespaces) }.joined(separator: ". "))"
        case .meeting(let text): "Next meeting \(text)"
        }
    }

    private static let grey = NSColor.white.withAlphaComponent(0.64)

    override func draw(_ dirtyRect: NSRect) {
        guard let content else { return }
        // Rounded at the bottom only: the upper corners lie above the edge of the display.
        NSColor.black.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height + 12), xRadius: 11, yRadius: 11).fill()
        let side = NotchSignController.side
        switch content {
        case .agent(let agent, let left, let right):
            draw(AgentGlyph.image(of: agent), color: Palette.nsColor(agent), in: NSRect(x: 9, y: (bounds.height - 16) / 2, width: 16, height: 16))
            draw(left, x: 32, width: side - 34)
            draw(right, x: bounds.width - side + 10, width: side - 14)
        case .meeting(let text):
            draw(NSImage(systemSymbolName: "calendar", accessibilityDescription: nil), color: Palette.nsColor(.geminiApp),
                 in: NSRect(x: 34, y: (bounds.height - 16) / 2, width: 16, height: 16))
            let line = NSAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                                                                     .foregroundColor: Palette.nsColor(.warm, dark: true)])
            line.draw(at: NSPoint(x: bounds.width - side + (side - line.size().width) / 2, y: (bounds.height - line.size().height) / 2))
        }
    }

    private func draw(_ figure: NotchSignController.Figure, x: CGFloat, width: CGFloat) {
        let top = NSMutableAttributedString(string: figure.name.isEmpty ? "" : figure.name + " ", attributes: [
            .font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: Self.grey])
        top.append(NSAttributedString(string: figure.value, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold), .foregroundColor: figure.color]))
        let cut = NSMutableParagraphStyle()
        cut.lineBreakMode = .byTruncatingTail
        let below = NSAttributedString(string: figure.detail, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular), .foregroundColor: Self.grey, .paragraphStyle: cut])
        let middle = bounds.midY
        top.draw(at: NSPoint(x: x, y: middle - 0.5))
        let height = below.size().height
        below.draw(in: NSRect(x: x, y: middle - 0.5 - height, width: width, height: height))
    }

    private func draw(_ image: NSImage?, color: NSColor, in box: NSRect) {
        guard let image else { return }
        let scale = min(box.width / image.size.width, box.height / image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let place = NSRect(x: box.midX - size.width / 2, y: box.midY - size.height / 2, width: size.width, height: size.height)
        let tinted = NSImage(size: size, flipped: false) { rect in
            image.draw(in: rect)
            color.setFill()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: place)
    }
}
