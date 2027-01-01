import AppKit
import SwiftUI
import IthiriBarKit

/// One thing said out of the closed notch.
struct NotchMessage: Identifiable {
    let id = UUID()
    let icon: AnyView
    let title: String
    let detail: String
    /// The mark at its end and that mark's colour.
    let symbol: String
    let color: Color
    /// Stands in the mark's place.
    var button: (title: String, action: () -> Void)?
    /// What a click does.
    let action: () -> Void
}

/// What hangs from the notch, and how large it is.
@Observable
final class NotchState {
    enum Content { case nothing, message(NotchMessage), panel }

    var content = Content.nothing
    /// The black shape's size: the notch's own while closed.
    var shape = CGSize.zero
    var notch = CGSize.zero
    var isGrown = false
    var isSettled = false
}

/// The windows at the notches, one on each display. Closed, a window is as large as the notch,
/// holds nothing and takes a click; one at a time opens and holds the panel.
final class NotchPanelController {
    var isEnabled = false { didSet { if isEnabled != oldValue { placeAll() } } }
    /// Whether a notch is drawn on each display that has none.
    var drawsMissingNotch = false { didSet { if drawsMissingNotch != oldValue { placeAll() } } }
    var opensByPointer = false
    /// Without the sign a missing notch is not drawn either; its place still takes the click.
    var showsSign = true { didSet { if showsSign != oldValue { updateClosedPlaces() } } }
    var showsSignInFullScreen = true {
        didSet {
            guard showsSignInFullScreen != oldValue else { return }
            onNotchChanged?()
        }
    }
    var appearance: NSAppearance? { didSet { places.forEach { $0.panel?.appearance = appearance } } }
    var root: (() -> AnyView)?
    var onOpened: (() -> Void)?
    var onClosed: (() -> Void)?
    var onNotchChanged: (() -> Void)?
    /// Another app may be in front, also where the notch stays the same.
    var onSpaceChanged: (() -> Void)?

    private(set) var isOpen = false
    private struct Place {
        let screen: NSScreen
        /// In screen coordinates.
        let notch: CGRect
        let isDrawn: Bool
        var isFullScreen = false
        var panel: NotchWindow?
        /// The app in front lies under this place; nothing ever lies under a real notch.
        var isOverApp: Bool { isDrawn && isFullScreen }

        mutating func lookForFullScreen(_ windows: [CGRect]) {
            isFullScreen = NotchGeometry.isFullScreen(screen: screen.frame, ordinaryTop: isDrawn ? screen.frame.maxY : screen.visibleFrame.maxY, windows: windows)
        }
    }
    private var places: [Place] = []
    /// The place that is open, or was last.
    private var active = 0
    private var place: Place? { places.indices.contains(active) ? places[active] : nil }
    var notches: [CGRect] { places.map(\.notch) }
    /// `strip` is what macOS keeps black in full screen beside a real notch: a point more than the notch.
    var signPlaces: [(notch: CGRect, isFullScreen: Bool, strip: CGRect?)] {
        places.compactMap { place in
            if place.isFullScreen && !showsSignInFullScreen { return nil }
            let screen = place.screen.frame, height = place.notch.height + 1
            let strip = CGRect(x: screen.minX, y: screen.maxY - height, width: screen.width, height: height)
            return (place.notch, place.isFullScreen, place.isFullScreen && !place.isDrawn ? strip : nil)
        }
    }
    var notch: CGRect? { place?.notch }
    private var screen: NSScreen? { place?.screen }
    private var panel: NotchWindow? { place?.panel }
    /// Opened by a click: it stays when the pointer leaves.
    private var isPinned = false
    /// Closed under the pointer: that must leave first, or the panel would open again at once.
    private var waitsForPointerToLeave = false

    private let state = NotchState()
    private var messages: [NotchMessage] = []
    private var isShowingMessage = false
    private var pointerWait: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var clickMonitors: [Any?] = []

    private static let restBeforeOpening: Duration = .milliseconds(220), restBeforeClosing: Duration = .milliseconds(350)
    private static let growing: TimeInterval = 0.38, messageTime: TimeInterval = 4
    static let messageHeight: CGFloat = 40
    /// As wide as the live sign.
    static func messageWidth(notch: CGFloat) -> CGFloat { notch + 2 * NotchSignController.side }

    init() {
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.placeAll() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                // It is on every Space, and would cover the new one.
                if self?.isOpen == true { self?.shut(animated: false) }
                self?.refreshFullScreen()
                self?.onSpaceChanged?()
                // Windows finish moving after the space-change notification.
                try? await Task.sleep(for: .seconds(1))
                self?.refreshFullScreen()
                self?.onNotchChanged?()
            }
        }
    }

    // MARK: Placing

    /// Puts a closed window at each display's notch, or takes them away.
    private func placeAll() {
        var found: [Place] = isEnabled ? NSScreen.screens.compactMap { screen in
            if let notch = NotchGeometry.notch(screen: screen.frame, safeTop: screen.safeAreaInsets.top, left: screen.auxiliaryTopLeftArea,
                                               right: screen.auxiliaryTopRightArea) {
                return Place(screen: screen, notch: notch, isDrawn: false)
            }
            guard drawsMissingNotch else { return nil }
            return Place(screen: screen, notch: NotchGeometry.drawnNotch(screen: screen.frame, visible: screen.visibleFrame), isDrawn: true)
        } : []
        let windows = found.isEmpty ? [] : ordinaryWindows()
        for index in found.indices { found[index].lookForFullScreen(windows) }
        guard found.map(\.notch) != notches || found.map(\.screen.frame) != places.map(\.screen.frame) else {
            updateFullScreen(from: found)
            return
        }
        shut(animated: false)
        closing?.cancel()
        messages = []
        places.forEach { $0.panel?.orderOut(nil) }
        places = found
        active = 0
        state.content = .nothing
        state.notch = notch?.size ?? .zero
        state.shape = state.notch
        for index in places.indices {
            let panel = makePanel()
            places[index].panel = panel
            applyClosedPlace(index)
        }
        onNotchChanged?()
    }

    /// The ordinary windows in AppKit's coordinates; the window server counts from the top left.
    private func ordinaryWindows() -> [CGRect] {
        guard let screen = NSScreen.screens.first else { return [] }
        let top = screen.frame.maxY
        return (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: NSNumber],
                  let x = bounds["X"], let y = bounds["Y"], let width = bounds["Width"], let height = bounds["Height"] else { return nil }
            return CGRect(x: CGFloat(x.doubleValue), y: top - CGFloat(y.doubleValue) - CGFloat(height.doubleValue),
                          width: CGFloat(width.doubleValue), height: CGFloat(height.doubleValue))
        }
    }

    private func refreshFullScreen() {
        guard !places.isEmpty else { return }
        let windows = ordinaryWindows()
        var found = places
        for index in found.indices { found[index].lookForFullScreen(windows) }
        updateFullScreen(from: found)
    }

    private func updateFullScreen(from found: [Place]) {
        guard places.map(\.isFullScreen) != found.map(\.isFullScreen) else { return }
        for index in places.indices { places[index].isFullScreen = found[index].isFullScreen }
        if place?.isOverApp == true { pointerWait?.cancel() }
        updateClosedPlaces()
        onNotchChanged?()
    }

    private func updateClosedPlaces() {
        for index in places.indices where index != active || (!isOpen && !isShowingMessage) { applyClosedPlace(index) }
    }

    private func applyClosedPlace(_ index: Int) {
        let place = places[index]
        guard let panel = place.panel else { return }
        (panel.contentView as? NotchPointerView)?.drawsNotch = showsSign && place.isDrawn && !place.isOverApp
        panel.setFrame(place.isOverApp ? NotchGeometry.fullScreenEdge(notch: place.notch) : place.notch, display: true)
        panel.orderFrontRegardless()
    }

    /// Makes the display with the pointer the one that opens next.
    private func goToPointer() {
        guard let index = places.firstIndex(where: { NSMouseInRect(NSEvent.mouseLocation, $0.screen.frame, false) }), index != active else { return }
        shut(animated: false)
        // At once: what would tidy up later would do it at the new place.
        closing?.cancel()
        pointerView?.host = nil
        state.content = .nothing
        applyClosedPlace(active)
        active = index
        waitsForPointerToLeave = false
        state.notch = places[index].notch.size
        state.shape = state.notch
    }

    private func makePanel() -> NotchWindow {
        let panel = NotchWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // Over the menu bar, as the black of the notch is.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.appearance = appearance
        // Said outright, the window takes clicks where it is clear too: over the closed notch.
        panel.ignoresMouseEvents = false
        panel.setAccessibilityLabel("IthiriBar at the notch")
        panel.onEscape = { [weak self] in self?.close() }
        let view = NotchPointerView()
        view.onPointer = { [weak self] in self?.pointer(isInside: $0) }
        view.onClick = { [weak self] in self?.clicked() }
        panel.contentView = view
        return panel
    }

    // MARK: Pointer

    private func pointer(isInside: Bool) {
        pointerWait?.cancel()
        if isInside, !isPinned, !isShowingMessage { goToPointer() }
        // The shrinking window says "left" too while the pointer rests on the notch.
        if !isOverNotch { waitsForPointerToLeave = false }
        guard opensByPointer, place?.isOverApp != true, !waitsForPointerToLeave, !isPinned, !isShowingMessage, isInside != isOpen else { return }
        pointerWait = Task { [weak self] in
            try? await Task.sleep(for: isInside ? Self.restBeforeOpening : Self.restBeforeClosing)
            guard !Task.isCancelled, let self, let panel = self.panel else { return }
            // A point more: at the very top edge the pointer is already outside the frame.
            let isStillInside = panel.frame.insetBy(dx: 0, dy: -1).contains(NSEvent.mouseLocation)
            guard isStillInside == isInside else { return }
            isInside ? self.open(pinned: false) : self.close()
        }
    }

    private var isOverNotch: Bool { notch?.insetBy(dx: 0, dy: -1).contains(NSEvent.mouseLocation) == true }

    /// A click on the notch, open or closed.
    func clicked() {
        pointerWait?.cancel()
        goToPointer()
        if isOpen, isPinned { return close() }
        open(pinned: true)
    }

    /// Whatever needs the keyboard, or must not go away with the pointer.
    func pin() {
        guard isOpen else { return }
        isPinned = true
        panel?.takesKeyboard = true
        panel?.makeKey()
    }

    // MARK: Opening and closing

    func open(pinned: Bool) {
        if !isOpen { goToPointer() }
        guard let notch, let screen, let panel else { return }
        if isOpen {
            if pinned { pin() }
            return
        }
        closing?.cancel()
        isShowingMessage = false
        messages = []
        isOpen = true
        state.content = .panel
        state.isGrown = false
        state.isSettled = false
        state.shape = notch.size
        // As large as it may get, until the page has said how large it is.
        show(size: CGSize(width: NotchOverview.width, height: screen.frame.height * 0.8))
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        clickMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in Task { @MainActor in self?.close() } },
            // The app's own windows, but not what belongs to the panel: its menus, questions and file chooser.
            NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
                if let window = event.window, window.level == .normal, window.sheetParent == nil, !(window is NSSavePanel) { self?.close() }
                return event
            },
        ]
        if pinned { pin() }
        panel.setAccessibilityElement(true)
        onOpened?()
    }

    func close() { shut(animated: true) }

    func toggle() { isOpen ? close() : open(pinned: true) }

    private func shut(animated: Bool) {
        guard isOpen || isShowingMessage else { return }
        pointerWait?.cancel()
        let wasOpen = isOpen
        isOpen = false
        isPinned = false
        isShowingMessage = false
        clickMonitors.compactMap { $0 }.forEach(NSEvent.removeMonitor)
        clickMonitors = []
        waitsForPointerToLeave = isOverNotch
        if wasOpen { onClosed?() }
        panel?.hasShadow = false
        if panel?.takesKeyboard == true {
            // Leaving the screen for a moment gives the keyboard back to the app in front.
            panel?.takesKeyboard = false
            panel?.orderOut(nil)
            panel?.orderFrontRegardless()
        }
        let moves = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(moves ? .smooth(duration: 0.24) : nil) {
            state.isGrown = false
            state.shape = state.notch
        }
        state.isSettled = false
        // Else the time of a message clicked away would end the next one early.
        closing?.cancel()
        closing = Task { [weak self] in
            if moves { try? await Task.sleep(for: .seconds(0.26)) }
            guard !Task.isCancelled, let self else { return }
            self.pointerView?.host = nil
            self.state.content = .nothing
            self.applyClosedPlace(self.active)
            self.nextMessage()
        }
    }

    private var pointerView: NotchPointerView? { panel?.contentView as? NotchPointerView }

    /// Gives the window its room at once; the shape grows inside it.
    private func show(size: CGSize) {
        guard let notch, let screen, let panel else { return }
        panel.setFrame(NotchGeometry.frame(size: size, notch: notch, screen: screen.frame), display: false)
        let view = NotchRootView(state: state, page: root ?? { AnyView(EmptyView()) },
                                 room: CGSize(width: screen.frame.width - 16, height: screen.frame.height - 60)) { [weak self] in self?.measured($0) }
        let host = NotchHostingView(rootView: view)
        host.sizingOptions = []
        pointerView?.host = host
        panel.orderFrontRegardless()
    }

    /// What hangs from the notch knows its size, or has changed it.
    private func measured(_ size: CGSize) {
        guard isOpen || isShowingMessage, let notch, let screen, let panel, size.height > notch.height else { return }
        let frame = NotchGeometry.frame(size: size, notch: notch, screen: screen.frame)
        let isFirst = !state.isGrown
        if frame != panel.frame { panel.setFrame(frame, display: true) }
        let moves = isFirst && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(moves ? .spring(duration: Self.growing, bounce: 0.18) : nil) {
            state.shape = frame.size
            state.isGrown = true
        }
        // The window's own shadow follows the shape, once that stands still.
        Task { [weak self] in
            if moves { try? await Task.sleep(for: .seconds(Self.growing + 0.1)) }
            guard let self, self.isOpen || self.isShowingMessage else { return }
            if isFirst { self.state.isSettled = true }
            panel.hasShadow = true
            panel.invalidateShadow()
        }
    }

    // MARK: Messages

    /// Says it as soon as those before it have been said; false when there is no notch to say
    /// it from. Nothing covers an open panel: what is new stands in it.
    @discardableResult
    func say(_ message: NotchMessage) -> Bool {
        guard notch != nil else { return false }
        guard !isOpen else { return true }
        messages.append(message)
        if !isShowingMessage { nextMessage() }
        return true
    }

    private func nextMessage() {
        guard !isOpen, !isShowingMessage, !messages.isEmpty else { return }
        goToPointer()
        guard let notch else { return }
        let message = messages.removeFirst()
        isShowingMessage = true
        state.content = .message(message)
        state.isGrown = false
        state.isSettled = false
        state.shape = notch.size
        show(size: CGSize(width: Self.messageWidth(notch: notch.width), height: notch.height + Self.messageHeight))
        NSAccessibility.post(element: panel as Any, notification: .announcementRequested,
                             userInfo: [.announcement: "\(message.title). \(message.detail)", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        closing?.cancel()
        closing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.messageTime))
            // It waits for a pointer that rests on it.
            while !Task.isCancelled, let panel = self?.panel, self?.isShowingMessage == true, panel.frame.contains(NSEvent.mouseLocation) {
                try? await Task.sleep(for: .seconds(0.5))
            }
            guard !Task.isCancelled, let self, self.isShowingMessage else { return }
            self.close()
        }
    }

    func messageClicked(_ action: () -> Void) {
        close()
        action()
    }
}

/// Takes the keyboard only when it was opened by a click, and never makes the app active.
private final class NotchWindow: NSPanel {
    var takesKeyboard = false
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { takesKeyboard }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    /// macOS keeps windows out of the menu bar; this one belongs there.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The first click does something, though the app is not the active one.
private final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Notices the pointer over the whole window, and holds what is in it.
private final class NotchPointerView: NSView {
    var onPointer: ((Bool) -> Void)?
    var onClick: (() -> Void)?
    /// Black while closed, where the display has no notch of its own.
    var drawsNotch = false { didSet { showNotch() } }
    var host: NSView? {
        didSet {
            showNotch()
            oldValue?.removeFromSuperview()
            guard let host else { return }
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            addSubview(host)
        }
    }

    private func showNotch() {
        wantsLayer = true
        layer?.backgroundColor = drawsNotch && host == nil ? .black : nil
        layer?.cornerRadius = drawsNotch && host == nil ? 9 : 0
        layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onPointer?(true) }
    override func mouseExited(with event: NSEvent) { onPointer?(false) }
    override func mouseDown(with event: NSEvent) { if host == nil { onClick?() } }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

// MARK: - Drawing

/// Black, straight at the top where it meets the edge of the display.
struct NotchShape: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous).path(in: rect)
    }
}

/// The black shape growing out of the notch, with the panel or a message in it.
private struct NotchRootView: View {
    let state: NotchState
    let page: () -> AnyView
    /// The most the display has room for.
    let room: CGSize
    let onSize: (CGSize) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                switch state.content {
                case .nothing: EmptyView()
                case .panel: page().frame(width: min(NotchOverview.width, room.width)).frame(maxHeight: room.height).fixedSize(horizontal: false, vertical: true)
                case .message(let message): NotchMessageView(message: message, notch: state.notch)
                }
            }
            .onGeometryChange(for: CGSize.self, of: \.size, action: onSize)
            .opacity(state.isGrown ? 1 : 0)
        }
        .frame(width: state.shape.width, height: state.shape.height, alignment: .top)
        .background {
            if !state.isSettled || !isPanel { Color.black }
        }
        .clipShape(NotchShape(radius: state.isGrown ? 26 : 9))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
    }

    private var isPanel: Bool {
        if case .panel = state.content { true } else { false }
    }
}

struct NotchMessageView: View {
    let message: NotchMessage
    let notch: CGSize

    var body: some View {
        HStack(spacing: 10) {
            Button { AppDependencies.shared.notch.panel.messageClicked(message.action) } label: {
                HStack(spacing: 10) {
                    message.icon.frame(width: 18, height: 18)
                    // As the live sign: what it is, a thin line, what belongs to it.
                    VStack(alignment: .leading, spacing: 3) {
                        Text(message.title).font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white)
                        Capsule().fill(message.color).frame(height: 2)
                        Text(message.detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.64))
                    }
                    .lineLimit(1)
                    if message.button == nil { Image(systemName: message.symbol).font(.system(size: 14)).foregroundStyle(message.color) }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let button = message.button {
                NotchPill(title: button.title, ink: NotchOverview.ink, isStrong: true) { AppDependencies.shared.notch.panel.messageClicked(button.action) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .frame(width: NotchPanelController.messageWidth(notch: notch.width), height: NotchPanelController.messageHeight)
        .padding(.top, notch.height)
    }
}
