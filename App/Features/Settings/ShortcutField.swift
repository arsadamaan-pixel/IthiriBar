import SwiftUI
import AppKit

struct ShortcutField: View {
    let shortcut: Shortcut?
    let onChange: (Shortcut?) -> Bool
    @State private var monitor: Any?
    @State private var recording = false
    @State private var refused = false

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Button(recording ? "Press a shortcut…" : shortcut?.label ?? "Record shortcut") { record() }
                if shortcut != nil {
                    Button { refused = !onChange(nil) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear shortcut")
                }
            }
            if refused { Text("Another app uses this shortcut.").font(.caption).foregroundStyle(.red) }
        }
        .onDisappear { stop() }
    }

    private func record() {
        stop()
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode != 53, let shortcut = Shortcut(event: event) {
                refused = !onChange(shortcut)
            }
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}
