import SwiftUI
import IthiriBarKit

/// A tool in the panel's last row, with what it shows and what it can do.
enum NotchTool: Identifiable {
    struct Tailscale {
        let state: TailscaleTool.State
        let problem: String?
        var isTurning: Bool?
        var turn: (Bool) -> Void = { _ in }
        var setExitNode: (String?) -> Void = { _ in }
        var openApp: () -> Void = {}
    }

    struct Monitor: Identifiable {
        let id: UInt32
        let name: String
        let brightness: Double
        let isSoftware: Bool
    }

    case tailscale(Tailscale)
    case windows(isAllowed: Bool, isListening: Bool, buttons: [WindowAction], setUp: () -> Void = {}, retry: () -> Void = {},
                 perform: (WindowAction) -> Void = { _ in })
    case lid
    case monitor([Monitor], set: (UInt32, Double) -> Void)
    case home(HomeTile.Content)

    var id: Int {
        switch self {
        case .tailscale: 0
        case .windows: 1
        case .lid: 2
        case .monitor: 3
        case .home: 4
        }
    }
}

struct NotchToolsRow: View {
    let tools: [NotchTool]
    let lid: LidSwitch?
    @Binding var showsDevices: Bool
    let ink: OrbitInk

    private var tailscale: NotchTool.Tailscale? {
        for case .tailscale(let value) in tools { return value }
        return nil
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(tools) { tool in
                    switch tool {
                    case .tailscale(let value): tailscaleTile(value)
                    case .windows(let isAllowed, let isListening, let buttons, let setUp, let retry, let perform):
                        windowsTile(isAllowed, isListening, buttons, setUp, retry, perform)
                    case .lid: if let lid { LidTile(lid: lid, ink: ink) }
                    case .monitor(let displays, let set): monitorTile(displays, set)
                    case .home(let home): HomeTile(home: home, now: .now, ink: ink)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if showsDevices, let tailscale, case .ready(let status) = tailscale.state {
                TailscaleDevices(tool: tailscale, status: status, ink: ink)
            }
        }
    }

    // MARK: Tiles

    @ViewBuilder
    private func tailscaleTile(_ tool: NotchTool.Tailscale) -> some View {
        let (note, text, color): (String, String, Color) = switch tool.state {
        case .missing: ("", "Not installed", ink.secondary)
        case .reading: ("", "Reading\u{2026}", ink.secondary)
        case .failed: ("Failed", "It did not answer", ink.level(.warm))
        case .ready(let status):
            switch status.state {
            case .connected: ("On", { "\($0) online" }(status.devices.filter { $0.isOnline && !$0.isSelf }.count), ink.level(.calm))
            case .stopped: ("Off", "Not connected", ink.secondary)
            case .signedOut: ("Signed out", "Needs a sign-in", ink.level(.warm))
            case .other(let word): (word, "", ink.secondary)
            }
        }
        NotchTile(title: "Tailscale", symbol: "circle.grid.3x3.fill", note: note, noteColor: color, ink: ink) {
            HStack {
                Text(tool.isTurning.map { $0 ? "Turning on\u{2026}" : "Turning off\u{2026}" } ?? tool.problem ?? text).lineLimit(2)
                Spacer(minLength: 4)
                if case .ready(let status) = tool.state {
                    switch status.state {
                    case .connected:
                        Button { showsDevices.toggle() } label: {
                            Image(systemName: showsDevices ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold))
                                .frame(width: 26, height: 24).background(ink.track, in: Capsule()).contentShape(Capsule())
                        }
                        .buttonStyle(.plain).accessibilityLabel(showsDevices ? "Hide the devices" : "Show the devices")
                        tailscaleSwitch(tool, isOn: true)
                    case .stopped: tailscaleSwitch(tool, isOn: false)
                    case .signedOut: NotchPill(title: "Open", ink: ink, action: tool.openApp)
                    case .other: EmptyView()
                    }
                }
            }
        }
    }

    private func tailscaleSwitch(_ tool: NotchTool.Tailscale, isOn: Bool) -> some View {
        Toggle("Tailscale", isOn: Binding(get: { tool.isTurning ?? isOn }, set: { tool.turn($0) }))
            .labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(ink.level(.calm)).disabled(tool.isTurning != nil)
    }

    private func windowsTile(_ isAllowed: Bool, _ isListening: Bool, _ buttons: [WindowAction], _ setUp: @escaping () -> Void,
                             _ retry: @escaping () -> Void, _ perform: @escaping (WindowAction) -> Void) -> some View {
        NotchTile(title: "Kavulu", symbol: "macwindow", note: isListening ? "On" : "Not working", noteColor: ink.level(isListening ? .calm : .warm), ink: ink) {
            if isListening, !buttons.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: min(4, buttons.count)), spacing: 6) {
                    ForEach(buttons, id: \.self) { action in
                        Button { perform(action) } label: {
                            Image(systemName: action.symbol).font(.system(size: 13)).frame(maxWidth: .infinity).frame(height: 26)
                                .background(ink.track, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).tip(action.title).accessibilityLabel(action.title)
                    }
                }
            } else {
                HStack {
                    Text(!isAllowed ? "Needs permission" : isListening ? "No buttons chosen" : "Hears no keys").foregroundStyle(ink.secondary).lineLimit(2)
                    Spacer(minLength: 4)
                    if isAllowed, !isListening { NotchPill(title: "Try again", ink: ink, action: retry) } else { NotchPill(title: "Set up", ink: ink, action: setUp) }
                }
            }
        }
    }

    private func monitorTile(_ displays: [NotchTool.Monitor], _ set: @escaping (UInt32, Double) -> Void) -> some View {
        NotchTile(title: "Monitor", symbol: "display", note: displays.count == 1 ? Format.percent(displays[0].brightness * 100) : "", noteColor: ink.secondary, ink: ink) {
            if displays.isEmpty {
                Text("No external monitor").foregroundStyle(ink.secondary)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(displays) { display in
                        if displays.count > 1 { Text(display.name).font(.system(size: 10.5)).foregroundStyle(ink.secondary).lineLimit(1) }
                        HStack(spacing: 7) {
                            Image(systemName: "sun.min").foregroundStyle(ink.secondary)
                            Slider(value: Binding(get: { display.brightness }, set: { set(display.id, $0) }), in: 0...1)
                                .controlSize(.small).tint(ink.agent(.geminiApp)).accessibilityLabel("Brightness of \(display.name)")
                            Image(systemName: "sun.max").foregroundStyle(ink.secondary)
                        }
                        if display.isSoftware { Text("software dimming").font(.system(size: 10)).foregroundStyle(ink.secondary) }
                    }
                }
            }
        }
    }
}

private struct LidTile: View {
    let lid: LidSwitch
    let ink: OrbitInk

    var body: some View {
        NotchTile(title: "Keep awake", symbol: "cup.and.saucer.fill", note: lid.isOn ? "On" : "Off", noteColor: lid.isOn ? ink.level(.warm) : ink.secondary, ink: ink) {
            HStack {
                Text(lid.words).lineLimit(2)
                Spacer(minLength: 4)
                Toggle("Keep awake", isOn: Binding(get: { lid.isOn }, set: { lid.set($0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(ink.level(.calm))
            }
        }
    }
}

/// The name and state of a tool, then its controls.
struct NotchTile<Content: View>: View {
    let title: String
    let symbol: String
    let note: String
    let noteColor: Color
    let ink: OrbitInk
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11)).frame(width: 16)
                Text(title).font(.system(size: 12.5, weight: .semibold)).layoutPriority(1)
                Spacer(minLength: 4)
                Text(note).font(.system(size: 11)).foregroundStyle(noteColor).minimumScaleFactor(0.8)
            }
            .lineLimit(1)
            content.font(.system(size: 11.5)).frame(minHeight: 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard(ink)
    }
}

struct NotchPill: View {
    let title: String
    let ink: OrbitInk
    var isStrong = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(isStrong ? ink.ground : ink.primary).fixedSize()
                .padding(.horizontal, 11).padding(.vertical, 5)
                .background(isStrong ? AnyShapeStyle(ink.level(.warm)) : AnyShapeStyle(ink.track), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The devices of the tailnet: copy an address, choose the exit node. A change of that can
/// break a remote connection, so it is asked twice.
private struct TailscaleDevices: View {
    let tool: NotchTool.Tailscale
    let status: TailscaleStatus
    let ink: OrbitInk

    private struct Wish: Equatable { let address: String?, name: String }
    @State private var wish: Wish?
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let wish {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(ink.level(.warm))
                    Text("\(question(wish)) Remote connections to and from this Mac may break.").foregroundStyle(ink.primary)
                    Spacer()
                    NotchPill(title: "Cancel", ink: ink) { self.wish = nil }
                    NotchPill(title: confirm(wish), ink: ink, isStrong: true) {
                        tool.setExitNode(wish.address)
                        self.wish = nil
                    }
                } else {
                    Text("Devices").font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    if let exit = status.devices.first(where: \.isExitNode) {
                        Text("Exit node: \(exit.name)").foregroundStyle(ink.secondary)
                        NotchPill(title: "Stop using it", ink: ink) { self.wish = Wish(address: nil, name: exit.name) }
                    }
                }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 6) {
                    ForEach(Array(status.devices.enumerated()), id: \.offset) { _, device in row(device) }
                }
            }
            .frame(height: CGFloat(min(4, (status.devices.count + 1) / 2)) * 34)
        }
        .font(.system(size: 11.5))
        .notchCard(ink)
    }

    private func question(_ wish: Wish) -> String {
        wish.address == nil ? "Stop using \(wish.name) as exit node?" : "Send all traffic through \(wish.name)?"
    }

    private func confirm(_ wish: Wish) -> String { wish.address == nil ? "Stop" : "Use it" }

    private func row(_ device: TailscaleStatus.Device) -> some View {
        HStack(spacing: 7) {
            Image(systemName: device.isOnline ? "circle.fill" : "circle").font(.system(size: 6)).foregroundStyle(device.isOnline ? ink.level(.calm) : ink.secondary)
                .accessibilityLabel(device.isOnline ? "online" : "offline")
            Text(device.name + (device.isSelf ? " (this Mac)" : "")).lineLimit(1)
            Spacer(minLength: 4)
            if device.offersExitNode, !device.isSelf, !device.isExitNode, device.isOnline, let address = device.address {
                Button("Exit node") { wish = Wish(address: address, name: device.name) }.buttonStyle(.plain).foregroundStyle(ink.secondary)
            }
            if let address = device.address {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(address, forType: .string)
                    copied = address
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        if copied == address { copied = nil }
                    }
                } label: {
                    Text(copied == address ? "Copied" : address).monospacedDigit().foregroundStyle(copied == address ? ink.level(.calm) : ink.secondary).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Copy \(address)")
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(ink.track.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}
