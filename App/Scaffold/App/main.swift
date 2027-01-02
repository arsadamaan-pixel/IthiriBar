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
// `IthiriBar --film <folder> [take]` records the notch at work, for the website.
if let flag = CommandLine.arguments.firstIndex(of: "--film"), CommandLine.arguments.count > flag + 1 {
    let rest = Array(CommandLine.arguments[(flag + 1)...])
    Task {
        do { try await Film.record(to: URL(filePath: rest[0]), only: rest.count > 1 ? rest[1] : nil) } catch { print("Not recorded: \(error)") }
        exit(0)
    }
    app.run()
}
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.run()
