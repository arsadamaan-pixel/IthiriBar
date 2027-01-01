import AppKit
import ScreenCaptureKit

/// The strip beside a real notch, which macOS keeps black in full screen, in the colour that the app
/// in front has at its top edge. Needs the Screen Recording permission; without it the strip stays black.
final class NotchStrip {
    private var window: NSWindow?
    private var reading: Task<Void, Never>?
    private var frame: CGRect?
    private var pointer: Any?

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }
    /// macOS asks the user once; later it only answers.
    static func ask() { CGRequestScreenCaptureAccess() }

    /// Reads the colour anew each time, and takes the strip away without a frame.
    func show(at frame: CGRect?) {
        guard let frame, Self.isAllowed else {
            reading?.cancel()
            reading = nil
            self.frame = nil
            window?.orderOut(nil)
            window = nil
            pointer.map(NSEvent.removeMonitor)
            pointer = nil
            return
        }
        if self.frame != frame {
            show(at: nil)
            self.frame = frame
        }
        // Not every move of the pointer is heard.
        giveWay()
        // A title bar that came down with the menu bar would give its own colour.
        guard reading == nil, window?.alphaValue != 0 else { return }
        reading = Task { [weak self] in
            let colors = await Self.colors(below: frame)
            guard !Task.isCancelled, let self else { return }
            self.reading = nil
            guard let colors, colors.count == 2 else { self.show(at: nil); return }
            self.paint(colors, at: frame)
        }
    }

    private func paint(_ colors: [CGImage], at frame: CGRect) {
        if window == nil {
            let window = StripWindow(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            // Over the black, under the words of a menu bar that comes down.
            window.level = .mainMenu
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.isReleasedWhenClosed = false
            window.setAccessibilityElement(false)
            let view = NSView()
            view.wantsLayer = true
            for index in colors.indices {
                let half = CALayer()
                half.frame = CGRect(x: CGFloat(index) * frame.width / 2, y: 0, width: frame.width / 2, height: frame.height)
                view.layer?.addSublayer(half)
            }
            window.contentView = view
            self.window = window
            // Those words are white: they need the black while the pointer has called them.
            pointer = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in Task { @MainActor in self?.giveWay() } }
        }
        for (half, color) in zip(window?.contentView?.layer?.sublayers ?? [], colors) { half.contents = color }
        window?.setFrame(frame, display: false)
        giveWay()
        window?.orderFrontRegardless()
    }

    private func giveWay() {
        guard let window else { return }
        let point = NSEvent.mouseLocation
        // A point more: at the very top edge the pointer is already outside the frame.
        if !window.frame.insetBy(dx: 0, dy: -1).contains(point) {
            window.alphaValue = 1
        } else if point.y >= window.frame.maxY - 2 {
            window.alphaValue = 0
            reading?.cancel()
            reading = nil
        }
    }

    /// The most frequent colour of each half just below `frame`: Split View may have two apps there.
    /// As a pixel of the picture itself, which keeps the display's colours exactly.
    private static func colors(below frame: CGRect) async -> [CGImage]? {
        // Screen capture counts from the top left.
        guard let screen = NSScreen.screens.first else { return nil }
        let top = screen.frame.maxY - frame.minY + 1
        let line = CGRect(x: frame.minX, y: top, width: frame.width, height: 1)
        // Not its async form: that crashes where no display is any more, for which macOS gives neither a picture nor an error.
        let image = await withCheckedContinuation { done in
            SCScreenshotManager.captureImage(in: line) { @Sendable image, _ in done.resume(returning: image) }
        }
        guard let image else { return nil }
        let pixels = NSBitmapImageRep(cgImage: image)
        return (0..<2).compactMap { half in
            let places = (0..<48).map { (half * 48 + $0) * image.width / 96 }
            let place = Dictionary(grouping: places) { pixels.colorAt(x: $0, y: 0) }.max { $0.value.count < $1.value.count }?.value.first
            return place.flatMap { image.cropping(to: CGRect(x: $0, y: 0, width: 1, height: 1)) }
        }
    }
}

/// macOS keeps windows out of the menu bar; this one belongs there.
private final class StripWindow: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
