import AppKit

/// The key that is held down to move windows.
nonisolated enum WindowTrigger: String, CaseIterable {
    case leftOption, rightOption, leftControl, rightControl, rightCommand, function

    var title: String {
        switch self {
        case .leftOption: "Left Option \u{2325}"
        case .rightOption: "Right Option \u{2325}"
        case .leftControl: "Left Control \u{2303}"
        case .rightControl: "Right Control \u{2303}"
        case .rightCommand: "Right Command \u{2318}"
        case .function: "Globe / fn"
        }
    }

    fileprivate var keyCode: Int64 {
        switch self {
        case .leftOption: 58
        case .rightOption: 61
        case .leftControl: 59
        case .rightControl: 62
        case .rightCommand: 54
        case .function: 63
        }
    }

    fileprivate var flag: CGEventFlags {
        switch self {
        case .leftOption, .rightOption: .maskAlternate
        case .leftControl, .rightControl: .maskControl
        case .rightCommand: .maskCommand
        case .function: .maskSecondaryFn
        }
    }
}

/// A key pressed while the trigger is held.
nonisolated struct WindowKey: Codable, Equatable {
    let code: UInt16
    let label: String
}

/// Listens for the trigger, and for the keys and the pointer only while it is held.
final class WindowKeys {
    enum Step { case began, moved, key(UInt16), ended, cancelled }

    /// Called for each step; the answer says whether a key was used, which then goes no further.
    var onStep: (Step) -> Bool = { _ in false }
    var trigger = WindowTrigger.leftOption { didSet { if trigger != oldValue { finish(.cancelled) } } }

    private var modifiers: CFMachPort?
    private var held: CFMachPort?
    private var sources: [CFRunLoopSource] = []
    private var isHeld = false
    /// Keys whose press was used: their release is kept from the app in front as well.
    private var used: Set<UInt16> = []

    var isRunning: Bool { modifiers != nil }

    /// False when macOS does not allow it.
    @discardableResult
    func start() -> Bool {
        guard modifiers == nil else { return true }
        guard let modifiers = tap([.flagsChanged]),
              let held = tap([.keyDown, .keyUp, .mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]) else { stop(); return false }
        CGEvent.tapEnable(tap: held, enable: false)
        self.modifiers = modifiers
        self.held = held
        return true
    }

    func stop() {
        finish(.cancelled)
        for source in sources { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        for port in [modifiers, held] { if let port { CFMachPortInvalidate(port) } }
        (sources, modifiers, held) = ([], nil, nil)
    }

    private func tap(_ types: [CGEventType]) -> CFMachPort? {
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let keys = Unmanaged<WindowKeys>.fromOpaque(context).takeUnretainedValue()
            nonisolated(unsafe) let event = event
            let passes = MainActor.assumeIsolated { keys.passes(type, event) }
            return passes ? Unmanaged.passUnretained(event) : nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return nil }
        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { CFMachPortInvalidate(port); return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        sources.append(source)
        return port
    }

    /// Whether the event goes on to the app in front.
    private func passes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // It is also said, a little late, when `finish` turns the second tap off itself.
            if let held, !CGEvent.tapIsEnabled(tap: held) { finish(.cancelled) }
            // A tap without permission would hold up the whole keyboard.
            if AXIsProcessTrusted(), let modifiers { CGEvent.tapEnable(tap: modifiers, enable: true) } else { stop() }
        case .flagsChanged:
            let others = event.flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand]).subtracting(trigger.flag)
            if isHeld {
                if !event.flags.contains(trigger.flag) { finish(.ended) } else if Int64(code) == trigger.keyCode || !others.isEmpty { finish(.cancelled) }
            } else if Int64(code) == trigger.keyCode, event.flags.contains(trigger.flag), others.isEmpty, let held {
                isHeld = true
                CGEvent.tapEnable(tap: held, enable: true)
                _ = onStep(.began)
            }
        case .keyDown:
            // The release was missed, as while a password was typed.
            guard event.flags.contains(trigger.flag) else { finish(.cancelled); return true }
            if used.contains(code) { return false }
            if onStep(.key(code)) { used.insert(code); return false }
            finish(.cancelled)
        case .keyUp:
            // Another app can take Escape's press for itself, but not its release.
            if code == 53 { finish(.cancelled) }
            return used.remove(code) == nil
        case .mouseMoved: _ = onStep(.moved)
        // A click, or any other key: the trigger was meant for the app in front.
        default: finish(.cancelled)
        }
        return true
    }

    private func finish(_ step: Step) {
        guard isHeld else { return }
        isHeld = false
        used = []
        if let held { CGEvent.tapEnable(tap: held, enable: false) }
        _ = onStep(step)
    }
}
