import SwiftUI
import IthiriBarKit

/// Moving windows: the switch, the permission it needs, and what each key and button does.
struct WindowSettings: View {
    @Environment(AppSettings.self) private var settings
    private var windows: WindowTool { AppDependencies.shared.notch.windows }

    /// Apps that listen for the same keys: both would move the window.
    private static let others = ["com.MrKai77.Loop": "Loop", "com.knollsoft.Rectangle": "Rectangle", "com.crowdcafe.windowmagnet": "Magnet"]
    @State private var rival: String?

    var body: some View {
        @Bindable var settings = settings
        let isOn = settings.tools.contains(.windows)
        Section {
            Toggle("Move and size windows", isOn: Binding(get: { isOn }, set: { on in
                settings.setTool(.windows, on)
                if on, !windows.isAllowed { windows.askForPermission() }
            }))
            if isOn {
                LabeledContent("Accessibility permission") {
                    if windows.isAllowed {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Allow\u{2026}") { windows.askForPermission() }.controlSize(.small)
                    }
                }
                if let rival {
                    Label("\(rival) is running and moves windows too. Quit it, or both will answer the same keys.", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange)
                }
            }
        } footer: {
            Footnote(isOn && !windows.isAllowed
                ? "macOS lets an app move the windows of others only with this permission. If IthiriBar is already in that list and switched on, remove it with \u{2212} and allow it again: macOS forgets it after an update."
                : "Hold the key below and point in a direction, or press one of the keys in the list. The notch panel gets buttons for it as well.")
        }
        // macOS sends no word when the permission is given: looked at only while this pane is open.
        .task {
            while !Task.isCancelled {
                windows.refresh()
                rival = NSWorkspace.shared.runningApplications.lazy.compactMap { $0.bundleIdentifier.flatMap { Self.others[$0] } }.first
                try? await Task.sleep(for: .seconds(1))
            }
        }
        Section {
            Picker("Hold this key", selection: $settings.windowTrigger) {
                ForEach(WindowTrigger.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Toggle("Show the wheel at the pointer", isOn: $settings.windowWheel)
            Toggle("Use the display the pointer is on", isOn: $settings.windowsFollowPointer)
            LabeledContent("Gap between windows") {
                HStack {
                    Slider(value: $settings.windowGap, in: 0...30, step: 2).frame(width: 140).accessibilityLabel("Gap between windows")
                    Text("\(Int(settings.windowGap)) pt").monospacedDigit().frame(width: 40, alignment: .trailing)
                }
            }
        } footer: {
            Footnote("The keys in the list, held together with this one, no longer reach the app in front: with Option, for example, \u{2325}\u{2190} does not jump by a word any more. Escape, a click or any other key ends the wheel without moving anything.")
        }
        .disabled(!isOn)
        Section {
            ForEach(WindowAction.allCases, id: \.self) { action in
                LabeledContent {
                    HStack(spacing: 14) {
                        WindowKeyField(key: settings.windowKeys[action]) { settings.setWindowKey($0, for: action) }
                        Toggle("Button in the panel for \(action.title)", isOn: Binding(get: { settings.windowButtons.contains(action) }, set: { settings.setWindowButton(action, $0) }))
                            .labelsHidden().toggleStyle(.checkbox).frame(width: 44)
                    }
                } label: {
                    Label(action.title, systemImage: action.symbol)
                }
            }
            Button("Back to the original keys and buttons") {
                settings.windowKeys = AppSettings.defaultWindowKeys
                settings.windowButtons = AppSettings.defaultWindowButtons
            }
        } header: {
            HStack {
                Text("Actions")
                Spacer()
                Text("Key").frame(width: 60)
                Text("In panel").frame(width: 60)
            }
        }
        .disabled(!isOn)
    }
}

/// Records one key, which counts only while the held key is down.
private struct WindowKeyField: View {
    let key: WindowKey?
    let onChange: (WindowKey?) -> Void
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 5) {
            Button(monitor == nil ? key?.label ?? "None" : "Press a key\u{2026}") { record() }.controlSize(.small)
            if key != nil {
                Button { onChange(nil) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear the key")
            }
        }
        .onDisappear { stop() }
    }

    private func record() {
        guard monitor == nil else { return stop() }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape ends the wheel, so it can mean nothing else.
            if event.keyCode != 53, let label = Shortcut.name(of: event) { onChange(WindowKey(code: event.keyCode, label: label)) }
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
