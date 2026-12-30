import OSLog
import AppKit
import SwiftUI

/// A small gauge drawn in the menu bar: a bar, a logo or a name, and a figure. Colours come in pairs
/// because the menu bar may be light or dark regardless of the app.
struct StatusItemGauge: Equatable {
    let name: String
    /// Drawn instead of the name, in the menu bar's ink whatever its own colours.
    let logo: NSImage?
    let value: String
    let fraction: Double
    let dark: NSColor
    let light: NSColor
    /// Tooltip and accessibility label.
    let summary: String
}

/// A transparent view laid over the status item's button that reports the pointer
/// entering and leaving it. Clicks pass through: it takes no events of its own.
private final class HoverTracking: NSView {
    private let onHover: (Bool) -> Void

    init(frame: NSRect, onHover: @escaping (Bool) -> Void) {
        self.onHover = onHover
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }
}

/// Owns the `NSStatusItem` and the `NSPopover` that hosts the SwiftUI panel.
///
/// The item shows either the app symbol or a gauge (bars and a short text). Left click
/// toggles the popover; right click shows a small menu whose items are all reachable from
/// Settings too.
final class StatusItemController: NSObject, NSPopoverDelegate {
    /// Symbol drawn when there is no gauge. Set by the app before `install()`.
    var symbolName = "gauge.with.dots.needle.50percent" {
        didSet { if symbolName != oldValue { render() } }
    }
    /// The size a standard menu bar symbol is drawn at (the bar is 22 pt; Apple's own extras
    /// use ~16 pt template images). Without this the symbol takes the button font's size.
    static let symbolSize: CGFloat = 16

    /// Bars and text instead of the symbol. nil → symbol.
    var gauge: StatusItemGauge? {
        didSet { if gauge != oldValue { render() } }
    }
    /// Tooltip and accessibility label while the symbol shows.
    var summary = StatusItemController.appName {
        didSet { if summary != oldValue { render() } }
    }
    /// Something needs attention. Draws a small mark beside whatever the item is showing,
    /// gauge or symbol. Monochrome on purpose: the menu bar tints what it likes, and a
    /// colour here would argue with the gauge's own colours, which already mean something.
    var alert = false {
        didSet { if alert != oldValue { render() } }
    }
    /// The Mac does not sleep when its lid closes: a small laptop stands beside the item.
    var keepsAwake = false {
        didSet { if keepsAwake != oldValue { render() } }
    }
    /// Builds the SwiftUI root of the popover. Set before `install()`.
    var panelRoot: (() -> AnyView)?
    /// nil follows the system. Applied to the popover only, so the status item glyph keeps
    /// matching the menu bar rather than the app's chosen theme.
    var appearance: NSAppearance? {
        didSet { popover.appearance = appearance }
    }

    var onOpenSettings: (() -> Void)?
    var onQuit: (() -> Void)?
    var onPanelOpened: (() -> Void)?
    var onPanelClosed: (() -> Void)?

    static var appName: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "App" }

    private var statusItem: NSStatusItem?
    private var popover = NSPopover()
    private var appearanceObservation: NSKeyValueObservation?
    private var renderPending = false

    /// Everything a render draws from. Kept so a render that would draw the same thing
    /// again does nothing: AppKit re-applies the button's appearance while it snapshots
    /// the item for each menu bar, and that fires the appearance observation, so a
    /// render on every notification had the item redrawing itself without end.
    private struct Rendered: Equatable {
        let gauge: StatusItemGauge?
        let symbolName: String
        let summary: String
        let alert: Bool
        let keepsAwake: Bool
        let dark: Bool
    }
    private var rendered: Rendered?
    private var globalMonitor: Any?
    private var resignObserver: NSObjectProtocol?

    var isPopoverShown: Bool { popover.isShown }

    // MARK: Lifecycle

    /// Takes the item out of the menu bar (the app lives in the Dock alone). The popover
    /// stays, to be shown from another anchor; `install()` puts the item back.
    func remove() {
        guard let item = statusItem else { return }
        closePopover()
        appearanceObservation = nil
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
        rendered = nil
        Log.statusItem.info("status item removed")
    }

    var isInstalled: Bool { statusItem != nil }

    func install() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.behavior = []
        statusItem = item

        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            // The menu bar turns light or dark with the wallpaper; the gauge's colours follow it.
            appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.render() }
            }
            // The menu bar's capsule behind the item under the pointer, as it is behind a
            // pressed one; it stays while the popover is up.
            let tracking = HoverTracking(frame: button.bounds) { [weak self] inside in
                guard let self, let button = self.statusItem?.button else { return }
                button.highlight(inside || self.popover.isShown)
            }
            button.addSubview(tracking)
        }
        // A new button has nothing drawn on it yet, whatever the last one showed.
        rendered = nil

        render()
        Log.statusItem.info("status item installed")
    }

    /// Replacing the button's image or tooltip while the popover is shown makes AppKit
    /// dismiss the popover, so a change that arrives then waits until it closes.
    func render() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            renderPending = true
            return
        }
        renderPending = false
        let dark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let next = Rendered(gauge: gauge, symbolName: symbolName,
                            summary: summary, alert: alert, keepsAwake: keepsAwake, dark: dark)
        guard next != rendered else { return }
        rendered = next
        if let gauge {
            button.toolTip = gauge.summary
            button.setAccessibilityLabel(gauge.summary)
            let picture = image(of: gauge, dark: dark, alert: alert)
            button.image = keepsAwake ? Self.withLaptop(picture, ink: dark ? .white : .black) : picture
            button.imagePosition = .imageOnly
            button.attributedTitle = NSAttributedString(string: "")
        } else {
            button.toolTip = summary
            button.setAccessibilityLabel(summary)
            button.attributedTitle = NSAttributedString(string: "")
            button.imagePosition = .imageOnly
            let glyph = NSImage(systemSymbolName: symbolName, accessibilityDescription: summary)?
                .withSymbolConfiguration(.init(pointSize: Self.symbolSize, weight: .regular))
            glyph?.isTemplate = true
            let picture = alert ? glyph.map(Self.marked) : glyph
            button.image = keepsAwake ? picture.map { Self.withLaptop($0, ink: .black) } : picture
        }
        if keepsAwake {
            let text = (gauge?.summary ?? summary) + "\nKeeps working with the lid closed"
            button.toolTip = text
            button.setAccessibilityLabel(text)
        }
    }

    private static func withLaptop(_ picture: NSImage, ink: NSColor) -> NSImage {
        guard let laptop = NSImage(systemSymbolName: "laptopcomputer", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium).applying(.init(paletteColors: [ink]))) else { return picture }
        let gap: CGFloat = 5, height = max(picture.size.height, laptop.size.height)
        let image = NSImage(size: NSSize(width: laptop.size.width + gap + picture.size.width, height: height), flipped: false) { _ in
            laptop.draw(in: NSRect(x: 0, y: (height - laptop.size.height) / 2, width: laptop.size.width, height: laptop.size.height))
            picture.draw(in: NSRect(x: laptop.size.width + gap, y: (height - picture.size.height) / 2,
                                    width: picture.size.width, height: picture.size.height))
            return true
        }
        image.isTemplate = picture.isTemplate
        return image
    }

    /// The turns come round again and again with the same figures: each is drawn once.
    private var drawn: [(gauge: StatusItemGauge, dark: Bool, alert: Bool, image: NSImage)] = []

    private func image(of gauge: StatusItemGauge, dark: Bool, alert: Bool) -> NSImage {
        if let known = drawn.first(where: { $0.gauge == gauge && $0.dark == dark && $0.alert == alert }) { return known.image }
        let image = Self.gaugeImage(gauge, dark: dark, alert: alert)
        // One for each provider is all that comes round.
        drawn = drawn.suffix(3) + [(gauge, dark, alert, image)]
        return image
    }

    /// The room the widest turn takes. Every turn gets the same, so the items beside this
    /// one stay where they are.
    private static let logoSize: CGFloat = 15
    private static let nameFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    private static let nameWidth = ceil(("Antigravity" as NSString).size(withAttributes: [.font: nameFont]).width)
    private static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    private static let textWidth = ceil(("100%" as NSString).size(withAttributes: [.font: valueFont]).width)

    /// A bar filled from the bottom, then the logo or name in the menu bar's ink and the figure in
    /// its level's colour. Not a template image: the colour means something.
    static func gaugeImage(_ gauge: StatusItemGauge, dark: Bool, alert: Bool) -> NSImage {
        let barWidth: CGFloat = 4, height: CGFloat = 16, gap: CGFloat = 5
        let markRoom: CGFloat = alert ? alertWidth + gap : 0
        let textStart = barWidth + gap + (gauge.logo == nil ? nameWidth : logoSize) + 4
        let image = NSImage(size: NSSize(width: textStart + textWidth + markRoom, height: height), flipped: false) { _ in
            let ink: NSColor = dark ? .white : .black
            let color = dark ? gauge.dark : gauge.light
            let full = NSRect(x: 0, y: 1, width: barWidth, height: height - 2)
            ink.withAlphaComponent(0.24).setFill()
            NSBezierPath(roundedRect: full, xRadius: 2, yRadius: 2).fill()
            if gauge.fraction > 0 {
                color.setFill()
                let lit = max(barWidth, full.height * min(1, gauge.fraction))
                NSBezierPath(roundedRect: NSRect(x: 0, y: 1, width: barWidth, height: lit), xRadius: 2, yRadius: 2).fill()
            }
            if let logo = gauge.logo {
                let size = logo.size, scale = logoSize / max(size.width, size.height)
                let place = NSRect(x: barWidth + gap + (logoSize - size.width * scale) / 2, y: (height - size.height * scale) / 2,
                                   width: size.width * scale, height: size.height * scale)
                logo.draw(in: place)
                ink.setFill()
                place.fill(using: .sourceAtop)
            } else {
                let name = NSAttributedString(string: gauge.name, attributes: [.font: nameFont, .foregroundColor: ink.withAlphaComponent(0.85)])
                name.draw(at: NSPoint(x: barWidth + gap, y: (height - name.size().height) / 2))
            }
            let text = NSAttributedString(string: gauge.value, attributes: [.font: valueFont, .foregroundColor: color])
            text.draw(at: NSPoint(x: textStart, y: (height - text.size().height) / 2))
            if alert { drawAlert(at: NSPoint(x: textStart + textWidth + gap, y: 0), height: height, ink: ink) }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = gauge.summary
        return image
    }

    /// An exclamation mark 2 pt wide: a stroke with a dot under it, sized to sit beside a
    /// 13 pt bar or a 16 pt symbol without becoming one of them.
    private static let alertWidth: CGFloat = 2

    private static func drawAlert(at origin: NSPoint, height: CGFloat, ink: NSColor) {
        let dot = alertWidth, gap: CGFloat = 1.5
        let stroke = (height * 0.46).rounded()
        // The whole mark, centred on the glyph beside it: dot at the bottom, stroke above.
        let bottom = origin.y + ((height - (stroke + gap + dot)) / 2).rounded()
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: origin.x, y: bottom, width: dot, height: dot)).fill()
        NSBezierPath(roundedRect: NSRect(x: origin.x, y: bottom + dot + gap, width: alertWidth, height: stroke),
                     xRadius: alertWidth / 2, yRadius: alertWidth / 2).fill()
    }

    /// The same mark beside a template glyph, in one template image so the menu bar tints
    /// both together.
    private static func marked(_ glyph: NSImage) -> NSImage {
        let gap: CGFloat = 3
        let size = NSSize(width: glyph.size.width + gap + alertWidth, height: glyph.size.height)
        let image = NSImage(size: size, flipped: false) { _ in
            glyph.draw(in: NSRect(origin: .zero, size: glyph.size))
            drawAlert(at: NSPoint(x: glyph.size.width + gap, y: 0), height: glyph.size.height, ink: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = glyph.accessibilityDescription
        return image
    }

    // MARK: Popover

    func showPopover() {
        guard let button = statusItem?.button else { return }
        showPopover(from: button, edge: .minY)
    }

    /// The same popover hanging off another view - the app's Dock icon, through an anchor
    /// parked over it - opening towards `edge`. Works with no status item installed.
    func showPopover(from anchor: NSView, edge: NSRectEdge) {
        guard !popover.isShown else { return }
        if popover.contentViewController == nil {
            popover.behavior = .transient
            popover.animates = true
            popover.delegate = self
            popover.appearance = appearance
            let host = NSHostingController(rootView: panelRoot?() ?? AnyView(EmptyView()))
            host.sizingOptions = [.preferredContentSize]
            popover.contentViewController = host
        }
        AppActivation.activate()
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: edge)
        popover.contentViewController?.view.window?.makeKey()
        if anchor === statusItem?.button {
            // The button's own mouse tracking un-highlights it when the click that opened
            // the popover ends, a moment after this; assert the capsule after that.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.popover.isShown else { return }
                self.statusItem?.button?.highlight(true)
            }
        }
        installMonitors()
        onPanelOpened?()
        Log.statusItem.debug("popover shown; app active=\(NSApp.isActive)")
    }

    func closePopover() {
        guard popover.isShown else { return }
        popover.performClose(nil)
    }

    func togglePopover() {
        popover.isShown ? closePopover() : showPopover()
    }

    func popoverDidClose(_ notification: Notification) {
        Log.statusItem.debug("popover closed")
        statusItem?.button?.highlight(false)
        removeMonitors()
        onPanelClosed?()
        // The panel and its window's pictures are some 30 MB, and a popover keeps its window:
        // all of it goes, and is built again when opened.
        popover.contentViewController = nil
        popover.delegate = nil
        popover = NSPopover()
        if renderPending { render() }
    }

    private func installMonitors() {
        removeMonitors()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            // While the app is not active (activation after a status item click is
            // asynchronous, and refused outright now and then), the click that lands on
            // our own popover reaches this monitor too. Only a click elsewhere closes it.
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                guard let self else { return }
                if let frame = self.popover.contentViewController?.view.window?.frame, frame.contains(location) { return }
                Log.statusItem.debug("closing popover: click outside")
                self.closePopover()
            }
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                Log.statusItem.debug("closing popover: app resigned active")
                self?.closePopover()
            }
        }
    }

    private func removeMonitors() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        globalMonitor = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
    }

    // MARK: Clicks & menu

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isSecondary = event?.type == .rightMouseUp || (event?.modifierFlags.contains(.control) ?? false)
        if isSecondary {
            closePopover()
            showMenu()
        } else {
            togglePopover()
        }
    }

    private func showMenu() {
        guard let item = statusItem else { return }
        let menu = NSMenu()
        menu.addItem(makeItem("Settings…", action: #selector(menuOpenSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(makeItem("Quit \(Self.appName)", action: #selector(menuQuit), key: "q"))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func makeItem(_ title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func menuOpenSettings() { onOpenSettings?() }
    @objc private func menuQuit() { onQuit?() }
}
