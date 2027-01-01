import Foundation
import IOKit
import IOKit.pwr_mgt

/// The small second process that keeps the Mac awake with its lid closed.
///
/// macOS keeps the lid setting when the process that made it dies, so the app does not make
/// it itself: a crash would leave the Mac awake in a bag. This process makes it, and takes it
/// back when its standard input closes, which happens however the app ends.
nonisolated enum LidGuard {
    static let flag = "--lid-guard"

    /// Runs until the app is gone. Each byte asks for the setting to be made again.
    static func run() -> Never {
        // A quit of the whole group must not end this before the setting is taken back.
        for number in [SIGINT, SIGTERM, SIGHUP] { signal(number, SIG_IGN) }
        var assertion: IOPMAssertionID = 0
        IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "IthiriBar keeps working with the lid closed" as CFString, &assertion)
        guard setLidSleep(allowed: false) else { exit(1) }
        var byte: UInt8 = 0
        while true {
            let count = read(STDIN_FILENO, &byte, 1)
            if count == 1 { _ = setLidSleep(allowed: false); continue }
            if count == -1, errno == EINTR { continue }
            break
        }
        exit(setLidSleep(allowed: true) ? 0 : 1)
    }

    /// The number is in Apple's `IOPMLibDefs.h`; its use is not documented.
    @discardableResult
    static func setLidSleep(allowed: Bool) -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        var port: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &port) == KERN_SUCCESS else { return false }
        defer { IOServiceClose(port) }
        var stopsSleep: UInt64 = allowed ? 0 : 1
        return IOConnectCallScalarMethod(port, UInt32(kPMSetClamshellSleepState), &stopsSleep, 1, nil, nil) == KERN_SUCCESS
    }

    /// Whether this Mac has a lid at all.
    static let hasLid = lidState() != nil
    static var isLidShut: Bool { lidState() == true }

    private static func lidState() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
    }
}
