import AppKit

// No SwiftUI `App` scene: every window the app has is an NSWindow of its own.
if CommandLine.arguments.dropFirst().first == LidGuard.flag { LidGuard.run() }
let app = NSApplication.shared
#if DEBUG
// `IthiriBar --render <folder>` draws the panel and the icon to pictures, and quits.
if let flag = CommandLine.arguments.firstIndex(of: "--render"), CommandLine.arguments.count > flag + 1 {
    Render.all(to: URL(filePath: CommandLine.arguments[flag + 1]))
    exit(0)
}
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.run()
