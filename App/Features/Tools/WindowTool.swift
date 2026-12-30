import AppKit

enum WindowTool {
    static let home = URL(string: "https://github.com/MrKai77/Loop")!
    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.MrKai77.Loop") != nil }

    enum Move: CaseIterable {
        case left, right, full, center
        var symbol: String {
            switch self {
            case .left: "rectangle.lefthalf.inset.filled"
            case .right: "rectangle.righthalf.inset.filled"
            case .full: "rectangle.inset.filled"
            case .center: "rectangle.center.inset.filled"
            }
        }
        var title: String {
            switch self {
            case .left: "Left half"
            case .right: "Right half"
            case .full: "Full screen"
            case .center: "Center"
            }
        }
        func perform() {
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.MrKai77.Loop") else { return }
            let path: String
            switch self {
            case .left: path = "left-half"
            case .right: path = "right-half"
            case .full: path = "maximize"
            case .center: path = "center"
            }
            guard let url = URL(string: "loop://run/\(path)") else { return }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            if NSRunningApplication.runningApplications(withBundleIdentifier: "com.MrKai77.Loop").isEmpty {
                config.hides = true
                NSWorkspace.shared.openApplication(at: app, configuration: config) { application, _ in
                    guard application != nil else { return }
                    Task { @MainActor in
                        let openConfig = NSWorkspace.OpenConfiguration()
                        openConfig.activates = false
                        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: openConfig)
                    }
                }
            } else {
                NSWorkspace.shared.open([url], withApplicationAt: app, configuration: config)
            }
        }
    }
}
