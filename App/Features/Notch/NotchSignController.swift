import AppKit
import IthiriBarKit

/// The live sign beside the closed notch: an agent's two limits or a running session.
/// A window of its own that lets every click through.
final class NotchSignController {
    /// A value over a thin line, with what belongs to it below.
    struct Figure: Equatable {
        enum Line: Equatable {
            /// Filled as far as `percent`, with the value above its end; the white dot is how much of the time is over.
            case meter(percent: Double, elapsed: Double?, color: NSColor)
            /// One piece for each thing.
            case pieces([NSColor])
        }

        let name: String
        let value: String
        let detail: String
        let color: NSColor
        let line: Line
    }

    struct Content: Equatable {
        let agent: Agent
        let left: Figure
        let right: Figure
    }

    static let side: CGFloat = 70
    private var panel: NSPanel?
    private var view: SignView?

    /// Shows `content` at `notch`, or takes the sign away. Nothing is drawn when it is the same.
    /// Clear, it has no black behind it, only the figures.
    func show(_ content: Content?, at notch: CGRect?, isClear: Bool, runs: Bool) {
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
        view?.isClear = isClear
        view?.show(content, runs: runs)
        panel?.orderFrontRegardless()
    }
}

/// Drawn once per change. The change is one soft fade that Core Animation runs, and half a
/// second in which the values run to their places.
final class SignView: NSView {
    var isClear = false { didSet { if isClear != oldValue { needsDisplay = true } } }
    private var content: NotchSignController.Content?
    /// Where the left and the right meter started this run, and how far it is, 0...1.
    private var start = [0.0, 0.0]
    private var progress = 1.0
    private var run: Task<Void, Never>?
    /// The meters shown last and whose they were. A session's turn in between does not make
    /// the same figures run again: that would cost more than all the rest of the sign.
    private var lastMeters: (subject: [String], ends: [Double])?

    private static let frames = 12, frameTime: Duration = .milliseconds(33)

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show(_ next: NotchSignController.Content, runs: Bool = false) {
        guard next != content else { return }
        let isSame = content.map { Self.subject($0) == Self.subject(next) } ?? false
        if content != nil, !isSame, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.4
            layer?.add(fade, forKey: "turn")
        }
        let ends = [next.left, next.right].map { Self.percent($0) ?? 0 }
        // A new figure of the same limits runs on from the old one, another agent's from 0.
        if [next.left, next.right].contains(where: { Self.percent($0) != nil }) {
            let subject = Self.subject(next)
            start = lastMeters.flatMap { $0.subject == subject ? $0.ends : nil } ?? [0, 0]
            lastMeters = (subject, ends)
        } else {
            start = ends
        }
        content = next
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(words(next))
        run?.cancel()
        progress = 1
        needsDisplay = true
        guard runs, start != ends else { return }
        progress = 0
        run = Task { [weak self] in
            for frame in 1...Self.frames {
                try? await Task.sleep(for: Self.frameTime)
                guard !Task.isCancelled, let self else { return }
                self.progress = 1 - pow(1 - Double(frame) / Double(Self.frames), 3)
                self.needsDisplay = true
            }
        }
    }

    /// What a content is about: while that stays, nothing fades and no value starts at 0 again.
    private static func subject(_ content: NotchSignController.Content) -> [String] {
        [content.agent.rawValue, content.left.name, content.right.name, percent(content.left) == nil ? content.left.detail : ""]
    }

    private static func percent(_ figure: NotchSignController.Figure) -> Double? {
        if case .meter(let percent, _, _) = figure.line { min(100, max(0, percent)) } else { nil }
    }

    /// What the meter on this side (0 left, 1 right) shows at this moment.
    private func shownPercent(_ figure: NotchSignController.Figure?, _ side: Int) -> Double? {
        figure.flatMap(Self.percent).map { start[side] + ($0 - start[side]) * progress }
    }

    private func words(_ content: NotchSignController.Content) -> String {
        let figures = [content.left, content.right].map { "\($0.name) \($0.value), \($0.detail)".trimmingCharacters(in: .whitespaces) }
        return "\(content.agent.title). \(figures.joined(separator: ". "))"
    }

    /// Grey would be lost on a white page.
    private var grey: NSColor { isClear ? .white : .white.withAlphaComponent(0.64) }
    /// The menu bar of a display without a notch is lower: 24 points must hold all three too.
    private var isLow: Bool { bounds.height < 28 }

    override func draw(_ dirtyRect: NSRect) {
        guard let content else { return }
        if isClear {
            // A dark edge around everything, so that it is read over a white page too. Twice: once is too faint.
            let edge = NSShadow()
            edge.shadowColor = .black
            edge.shadowBlurRadius = 2.5
            edge.set()
            drawFigures(content)
            return drawFigures(content)
        }
        // Rounded at the bottom only: the upper corners lie above the edge of the display.
        NSColor.black.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height + 12), xRadius: 11, yRadius: 11).fill()
        drawFigures(content)
    }

    private func drawFigures(_ content: NotchSignController.Content) {
        let side = NotchSignController.side
        Self.logo(of: content.agent)?.draw(in: NSRect(x: 6, y: bounds.midY - 7, width: 14, height: 14))
        draw(content.left, 0, x: 24, width: side - 27)
        draw(content.right, 1, x: bounds.width - side + 6, width: side - 18)
    }

    private func draw(_ figure: NotchSignController.Figure, _ side: Int, x: CGFloat, width: CGFloat) {
        let line = NSRect(x: x, y: bounds.midY - 1, width: width, height: 2)
        let isMeter = Self.percent(figure) != nil
        let valueFont = NSFont.monospacedDigitSystemFont(ofSize: (isLow ? 9.5 : 10.5) - (isMeter ? 0 : 0.5), weight: .bold)
        let nameFont = NSFont.systemFont(ofSize: isLow ? 8 : 8.5, weight: .semibold)
        let detailFont = NSFont.monospacedDigitSystemFont(ofSize: isLow ? 8 : 8.5, weight: .regular)
        let above: CGFloat = isLow ? 1.5 : 3, below: CGFloat = isLow ? 2.5 : 4
        // Words may go a little past the line's end: to the notch, or into the free corner.
        let room = width + (side == 0 ? 3 : 8)
        let shown = shownPercent(figure, side)
        let counts = progress < 1 && figure.value.hasSuffix("%")
        let value = Self.text([(counts ? Format.percent(shown ?? 0) : figure.value, valueFont, figure.color)])
        let valueWidth = min(isMeter ? width : room, ceil(value.size().width))
        let valueX = shown.map { x + min(width - valueWidth, max(0, width * $0 / 100 - valueWidth / 2)) } ?? x
        value.draw(in: NSRect(x: valueX, y: line.maxY + above + valueFont.descender, width: valueWidth, height: value.size().height))

        let detail = Self.text(figure.name.isEmpty ? [(figure.detail, detailFont, grey)]
            : [(figure.name + " ", nameFont, .white), (figure.detail, detailFont, grey)])
        detail.draw(in: NSRect(x: x, y: line.minY - below - detailFont.capHeight + detailFont.descender, width: room, height: detail.size().height))

        drawLine(figure, line, shown: shown, dotSize: isLow ? 4 : 5, rim: isLow ? 0.5 : 1)
    }

    private func drawLine(_ figure: NotchSignController.Figure, _ line: NSRect, shown: Double?, dotSize size: CGFloat, rim: CGFloat) {
        let x = line.minX, width = line.width
        switch figure.line {
        case .meter(_, let elapsed, let color):
            Self.fill(line, color.withAlphaComponent(0.33))
            if let shown, shown > 0 { Self.fill(NSRect(x: x, y: line.minY, width: max(2, width * shown / 100), height: 2), color) }
            if let elapsed {
                let dot = NSRect(x: x + (width - size) * elapsed, y: line.midY - size / 2, width: size, height: size)
                NSColor.black.setFill()
                NSBezierPath(ovalIn: dot.insetBy(dx: -rim, dy: -rim)).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
        case .pieces(let colors):
            let space: CGFloat = 2, piece = max(1, (width - space * CGFloat(colors.count - 1)) / CGFloat(max(1, colors.count)))
            for (index, color) in colors.enumerated() {
                Self.fill(NSRect(x: x + CGFloat(index) * (piece + space), y: line.minY, width: piece, height: 2), color)
            }
        }
    }

    private static func fill(_ rect: NSRect, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
    }

    private static func text(_ parts: [(String, NSFont, NSColor)]) -> NSAttributedString {
        let cut = NSMutableParagraphStyle()
        cut.lineBreakMode = .byTruncatingTail
        let whole = NSMutableAttributedString()
        for (text, font, color) in parts {
            whole.append(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: cut]))
        }
        return whole
    }

    /// Tinted once each: doing it again for every step of a run took most of its time.
    private static var logos: [Agent: NSImage] = [:]

    /// The agent's mark in its colour.
    private static func logo(of agent: Agent) -> NSImage? {
        if let logo = logos[agent] { return logo }
        guard let image = AgentGlyph.image(of: agent) else { return nil }
        let color = Palette.nsColor(agent), scale = 14 / max(image.size.width, image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        let logo = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            image.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
            color.setFill()
            rect.fill(using: .sourceAtop)
            return true
        }
        logos[agent] = logo
        return logo
    }
}
