import AppKit
import Observation
import IthiriBarKit

/// Moves and sizes the window in front: by the buttons in the notch panel, or while a key is
/// held, by a second key or by pointing at a direction.
@Observable
final class WindowTool {
    /// Whether the user has allowed it under Accessibility in System Settings.
    private(set) var isAllowed = AXIsProcessTrusted()
    /// Whether the held key was being listened for at the last look.
    private(set) var isListening = false

    @ObservationIgnored var isEnabled = false { didSet { if isEnabled != oldValue { refresh() } } }
    @ObservationIgnored var assigned: [WindowAction: WindowKey] = [:]
    @ObservationIgnored var showsWheel = true
    @ObservationIgnored let mover = WindowMover()
    @ObservationIgnored let keys = WindowKeys()
    @ObservationIgnored private let wheel = WindowWheel()

    /// Where the pointer was when the key went down; nil once a key or a click has taken over.
    @ObservationIgnored private var start: CGPoint?
    @ObservationIgnored private var chosen: WindowAction?
    @ObservationIgnored private var appearing: Task<Void, Never>?

    /// How far the pointer must go before it means a direction.
    private static let reach: CGFloat = 24

    init() { keys.onStep = { [weak self] in self?.step($0) ?? false } }

    /// Looks at the permission again, and listens or stops accordingly. macOS sends no word of a change.
    func refresh() {
        let allowed = AXIsProcessTrusted()
        if allowed != isAllowed { isAllowed = allowed }
        if isEnabled && allowed { keys.start() } else { keys.stop() }
        if keys.isRunning != isListening { isListening.toggle() }
    }

    /// macOS shows its own question, once; the list in System Settings is opened too.
    func askForPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func perform(_ action: WindowAction) {
        guard isAllowed else { return }
        mover.perform(action)
    }

    /// Not within the key's own event: an app that hangs would hold up the keyboard.
    private func performSoon(_ action: WindowAction) { Task { mover.perform(action) } }

    private func step(_ step: WindowKeys.Step) -> Bool {
        switch step {
        case .began:
            guard showsWheel else { return true }
            start = NSEvent.mouseLocation
            // A moment later, so that typing with this key does not make it flash.
            appearing = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, let self, let start = self.start else { return }
                self.wheel.show(at: start, self.chosen)
            }
        case .moved:
            guard let start else { return true }
            let now = NSEvent.mouseLocation
            // AppKit's heights grow upwards.
            let next = WindowAction.pointed(from: CGPoint(x: start.x, y: -start.y), to: CGPoint(x: now.x, y: -now.y), reach: Self.reach)
            guard next != chosen else { return true }
            chosen = next
            wheel.show(at: start, next)
            wheel.outline(next.flatMap(mover.preview))
        case .key(let code):
            guard let action = assigned.first(where: { $0.value.code == code })?.key else { return false }
            clear()
            performSoon(action)
        case .ended:
            let action = chosen
            clear()
            if let action { performSoon(action) }
        case .cancelled: clear()
        }
        return true
    }

    private func clear() {
        appearing?.cancel()
        (appearing, start, chosen) = (nil, nil, nil)
        wheel.hide()
    }
}

extension WindowAction {
    var symbol: String {
        switch self {
        case .leftHalf: "rectangle.lefthalf.inset.filled"
        case .rightHalf: "rectangle.righthalf.inset.filled"
        case .topHalf: "rectangle.tophalf.inset.filled"
        case .bottomHalf: "rectangle.bottomhalf.inset.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .maximize: "rectangle.inset.filled"
        case .center: "rectangle.center.inset.filled"
        case .fullScreen: "arrow.up.left.and.arrow.down.right"
        case .nextDisplay: "display.2"
        case .minimizeOthers: "rectangle.stack.badge.minus"
        case .restore: "arrow.uturn.backward"
        }
    }
}
