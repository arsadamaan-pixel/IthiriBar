import OSLog

nonisolated enum Log {
    /// The bundle id, so `make logs` and Console filter on it: `subsystem == "com.ithiribar.app"`.
    static let subsystem = Bundle.main.bundleIdentifier ?? "app"
    static let app = Logger(subsystem: subsystem, category: "app")
    static let statusItem = Logger(subsystem: subsystem, category: "statusItem")
}
