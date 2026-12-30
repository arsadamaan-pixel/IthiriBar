import AppKit
import IOKit.ps
import Observation
import OSLog
import IthiriBarKit

/// "Lid closed": keeps the Mac working with its lid closed, until it is turned off, the
/// battery is nearly empty, the Mac is too hot, or the app ends.
@Observable
final class LidSwitch {
    private(set) var isOn = false
    /// Why it could not be turned on, or turned itself off.
    private(set) var note: String?
    /// It turned itself off: said in a notification, as nobody may be looking.
    @ObservationIgnored var onStopped: ((String) -> Void)?

    @ObservationIgnored private var guardian: Process?
    @ObservationIgnored private var line: Pipe?
    @ObservationIgnored private var powerSource: CFRunLoopSource?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// Set while it is on. Found at the start, it means that app and guard both died.
    private static let leftOnKey = "lidSwitchIsOn"

    func start() {
        guard UserDefaults.standard.bool(forKey: Self.leftOnKey) else { return }
        LidGuard.setLidSleep(allowed: true)
        UserDefaults.standard.set(false, forKey: Self.leftOnKey)
    }

    func set(_ on: Bool) { on ? turnOn() : turnOff(because: nil) }

    private func turnOn() {
        guard !isOn, LidGuard.hasLid, let program = Bundle.main.executableURL else { return }
        if let stop = Self.stopReason() {
            note = Self.words(stop)
            return
        }
        let process = Process(), input = Pipe()
        process.executableURL = program
        process.arguments = [LidGuard.flag]
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] ended in
            Task { @MainActor in self?.guardEnded(ended) }
        }
        do { try process.run() } catch {
            note = "macOS did not allow it."
            Log.app.error("lid guard did not start: \(error.localizedDescription, privacy: .public)")
            return
        }
        // Only the guard may hold the reading end, or its input would never close.
        try? input.fileHandleForReading.close()
        // Writing to a guard that has died must fail, not end the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        guardian = process
        line = input
        isOn = true
        note = nil
        UserDefaults.standard.set(true, forKey: Self.leftOnKey)
        watch()
        Log.app.notice("lid switch on")
    }

    private func turnOff(because stop: LidRule.Stop?) {
        guard isOn else { return }
        isOn = false
        unwatch()
        let ending = guardian
        guardian = nil
        // The guard takes the setting back when its input closes. That is waited for, so that
        // it cannot undo what the next one sets.
        try? line?.fileHandleForWriting.close()
        line = nil
        ending?.waitUntilExit()
        UserDefaults.standard.set(false, forKey: Self.leftOnKey)
        note = stop.map(Self.words)
        if let note { onStopped?(note) }
        Log.app.notice("lid switch off")
    }

    /// The guard ended by itself: nothing keeps the setting in order any more.
    private func guardEnded(_ process: Process) {
        guard process === guardian else { return }
        LidGuard.setLidSleep(allowed: true)
        turnOff(because: nil)
        note = "It stopped by itself. Turn it on again if you need it."
        onStopped?(note!)
    }

    // MARK: Watching

    private func watch() {
        let me = Unmanaged.passUnretained(self).toOpaque()
        powerSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let lid = Unmanaged<LidSwitch>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { lid.check() }
        }, me)?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        let center = NotificationCenter.default
        for name in [ProcessInfo.thermalStateDidChangeNotification, NSApplication.didChangeScreenParametersNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.check() }
            })
        }
    }

    private func unwatch() {
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        powerSource = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    /// macOS may forget the setting when the charger or a monitor comes or goes: it is made
    /// again each time.
    private func check() {
        guard isOn else { return }
        if let stop = Self.stopReason() { return turnOff(because: stop) }
        try? line?.fileHandleForWriting.write(contentsOf: Data([1]))
    }

    private static func stopReason() -> LidRule.Stop? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let onBattery = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        let battery = sources.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }?[kIOPSCurrentCapacityKey] as? Int
        return LidRule.stop(battery: battery, isOnBattery: onBattery, isTooHot: ProcessInfo.processInfo.thermalState == .critical)
    }

    private static func words(_ stop: LidRule.Stop) -> String {
        switch stop {
        case .battery: "Off, because the battery is at \(LidRule.lowestBattery)% or less."
        case .heat: "Off, because the Mac is too hot."
        }
    }
}
