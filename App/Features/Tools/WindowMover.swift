import AppKit
import IthiriBarKit

/// Moves the windows of other apps through macOS's Accessibility interface, which the user
/// must allow in System Settings.
final class WindowMover {
    /// Space between windows and at the edges of the display.
    var gap: CGFloat = 0
    /// Windows go to the display the pointer is on, instead of staying on their own.
    var followsPointer = true

    private var before: [AXUIElement: (frame: CGRect, placed: CGRect)] = [:]
    private var work: Task<Void, Never>?

    /// Speaking to an app that hangs must not make this one hang for long.
    init() { AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5) }

    func perform(_ action: WindowAction) {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        guard let window = Self.window(kAXFocusedWindowAttribute, of: owner) ?? Self.window(kAXMainWindowAttribute, of: owner) else { return }
        let pointer = NSEvent.mouseLocation
        work?.cancel()
        work = Task { await perform(action, on: window, of: owner, pid: app.processIdentifier, pointer: pointer) }
    }

    /// Where the window in front would go, for the preview, in AppKit's coordinates.
    func preview(_ action: WindowAction) -> CGRect? {
        guard let screen = followsPointer ? Self.screen(at: NSEvent.mouseLocation) : frontScreen() else { return nil }
        return action.frame(in: Self.visible(screen), size: .zero, gap: gap).map(Self.flip)
    }

    private func perform(_ action: WindowAction, on window: AXUIElement, of owner: AXUIElement, pid: pid_t, pointer: CGPoint) async {
        switch action {
        case .minimizeOthers: return await minimizeOthers(but: window, of: pid)
        case .fullScreen: return Self.set(window, "AXFullScreen", !Self.isFullScreen(window))
        default: break
        }
        if Self.isFullScreen(window) {
            Self.set(window, "AXFullScreen", false)
            // macOS moves the window back with an animation, and ignores a new place until it is over.
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                if !Self.isFullScreen(window) { break }
            }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
        }
        guard let frame = Self.frame(window), let own = Self.screen(showing: frame) else { return }
        let wished: CGRect, area: CGRect
        switch action {
        case .restore:
            guard let old = before.removeValue(forKey: window)?.frame else { return }
            (wished, area) = (old, Self.visible(Self.screen(showing: old) ?? own))
            place(window, of: owner, at: wished, in: area)
            return
        case .nextDisplay:
            let screens = NSScreen.screens
            guard screens.count > 1, let index = screens.firstIndex(of: own) else { return }
            area = Self.visible(screens[(index + 1) % screens.count])
            wished = WindowPlace.moved(frame, from: Self.visible(own), to: area)
        default:
            area = Self.visible(followsPointer ? Self.screen(at: pointer) ?? own : own)
            guard let place = action.frame(in: area, size: frame.size, gap: gap) else { return }
            wished = place
        }
        place(window, of: owner, at: wished, in: area)
        // The place to go back to is the one the user chose, not one this put it in.
        let first = before[window].flatMap { $0.placed == frame ? $0.frame : nil } ?? frame
        if before.count > 100 { before.removeAll() }
        before[window] = (first, Self.frame(window) ?? wished)
    }

    private func place(_ window: AXUIElement, of owner: AXUIElement, at wished: CGRect, in area: CGRect) {
        // With this on, as a screen reader leaves it, some apps slide to the place and stop on the way.
        let enhanced = "AXEnhancedUserInterface"
        let wasEnhanced = Self.value(owner, enhanced) as? Bool == true
        if wasEnhanced { Self.set(owner, enhanced, false) }
        // The size twice: the first is cut where the window still is, on a smaller display say.
        Self.setSize(window, wished.size)
        Self.setOrigin(window, wished.origin)
        Self.setSize(window, wished.size)
        if let now = Self.frame(window), now.width > wished.width + 1 || now.height > wished.height + 1 {
            Self.setOrigin(window, WindowPlace.inside(area, origin: wished.origin, size: now.size))
        }
        if wasEnhanced { Self.set(owner, enhanced, true) }
    }

    private func minimizeOthers(but kept: AXUIElement, of pid: pid_t) async {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isHidden && app != .current {
            let owner = AXUIElementCreateApplication(app.processIdentifier)
            for window in Self.value(owner, kAXWindowsAttribute) as? [AXUIElement] ?? []
            where window != kept && !Self.isFullScreen(window) && Self.value(window, kAXMinimizedAttribute) as? Bool == false {
                Self.set(window, kAXMinimizedAttribute, true)
            }
            // The app goes on answering between two others.
            await Task.yield()
            guard !Task.isCancelled else { return }
        }
    }

    // MARK: Displays

    private func frontScreen() -> NSScreen? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current,
              let window = Self.window(kAXFocusedWindowAttribute, of: AXUIElementCreateApplication(app.processIdentifier)),
              let frame = Self.frame(window) else { return nil }
        return Self.screen(showing: frame)
    }

    private static func flip(_ rect: CGRect) -> CGRect {
        WindowPlace.flipped(rect, firstDisplayHeight: NSScreen.screens.first?.frame.height ?? 0)
    }

    private static func visible(_ screen: NSScreen) -> CGRect { flip(screen.visibleFrame) }

    static func screen(at point: CGPoint) -> NSScreen? { NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } }

    private static func screen(showing frame: CGRect) -> NSScreen? {
        func shared(_ screen: NSScreen) -> CGFloat {
            let part = flip(screen.frame).intersection(frame)
            return part.isNull ? 0 : part.width * part.height
        }
        return NSScreen.screens.max { shared($0) < shared($1) }
    }

    // MARK: Accessibility

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func window(_ name: String, of owner: AXUIElement) -> AXUIElement? {
        guard let value = value(owner, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func isFullScreen(_ window: AXUIElement) -> Bool { value(window, "AXFullScreen") as? Bool == true }

    private static func set(_ element: AXUIElement, _ name: String, _ on: Bool) {
        AXUIElementSetAttributeValue(element, name as CFString, on as CFBoolean)
    }

    private static func frame(_ window: AXUIElement) -> CGRect? {
        guard let place = value(window, kAXPositionAttribute), CFGetTypeID(place) == AXValueGetTypeID(),
              let extent = value(window, kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(place as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func setOrigin(_ window: AXUIElement, _ origin: CGPoint) {
        var origin = origin
        if let value = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) }
    }

    private static func setSize(_ window: AXUIElement, _ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) }
    }
}
