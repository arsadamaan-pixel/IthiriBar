import AppKit
import IOKit.ps
import IOKit.pwr_mgt
import Observation
import OSLog
import IthiriBarKit

/// "Keep awake": the Mac does not go to sleep by itself, and if wished not when its lid closes
/// either, until it is turned off, its time is over, the battery is nearly empty, the Mac is
/// too hot, or the app ends.
@Observable
final class LidSwitch {
    private(set) var isOn = false
    /// Whether it goes on with the lid closed.
    private(set) var holdsLid = false
    /// When it ends by itself, if a time was set.
    private(set) var endsAt: Date?
    /// Why it could not be turned on, or turned itself off.
    private(set) var note: String?
    /// It turned itself off: said in a notification, as nobody may be looking.
    @ObservationIgnored var onStopped: ((String) -> Void)?

    // What the user chose in Settings; a change counts at once.
    @ObservationIgnored var wantsLid = true { didSet { if isOn, wantsLid != oldValue { wantsLid ? startGuard() : endGuard() } } }
    @ObservationIgnored var wantsScreen = false { didSet { if isOn, wantsScreen != oldValue { holdScreen(wantsScreen) } } }
    @ObservationIgnored var hours = 0 { didSet { if isOn, hours != oldValue { startClock() } } }

    /// macOS drops both when the app ends, however it ends.
    @ObservationIgnored private var awake: IOPMAssertionID = 0
    @ObservationIgnored private var screen: IOPMAssertionID = 0
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var guardian: Process?
    @ObservationIgnored private var line: Pipe?
    @ObservationIgnored private var powerSource: CFRunLoopSource?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// Set while it is on. Found at the start, it means that app and guard both died.
    private static let leftOnKey = "lidSwitchIsOn"

    /// `withLid` nil leaves it off.
    func start(withLid: Bool?) {
        if UserDefaults.standard.bool(forKey: Self.leftOnKey) {
            LidGuard.setLidSleep(allowed: true)
            UserDefaults.standard.set(false, forKey: Self.leftOnKey)
        }
        if let withLid { turnOn(withLid: withLid) }
    }

    func set(_ on: Bool) { on ? turnOn(withLid: wantsLid) : turnOff(because: nil) }

    private func turnOn(withLid: Bool) {
        guard !isOn else { return }
        note = nil
        if let stop = Self.stopReason() {
            note = Self.words(stop)
            return
        }
        guard IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          "IthiriBar keeps the Mac awake" as CFString, &awake) == kIOReturnSuccess else {
            note = "macOS did not allow it."
            return
        }
        isOn = true
        holdScreen(wantsScreen)
        startClock()
        watch()
        if withLid { startGuard() }
        Log.app.notice("keep awake on")
    }

    private func holdScreen(_ on: Bool) {
        if screen != 0 { IOPMAssertionRelease(screen) }
        screen = 0
        if on {
            IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "IthiriBar keeps the screen on" as CFString, &screen)
        }
    }

    private func startClock() {
        clock?.cancel()
        guard hours > 0 else { return endsAt = nil }
        let end = Date.now.addingTimeInterval(Double(hours) * 3600)
        endsAt = end
        clock = Task { [weak self] in
            // The continuous clock goes on should the Mac sleep all the same.
            try? await Task.sleep(until: .now + .seconds(end.timeIntervalSinceNow), clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.turnOff(because: nil)
        }
    }

    private func startGuard() {
        guard guardian == nil, LidGuard.hasLid, let program = Bundle.main.executableURL else { return }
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
            note = "macOS did not allow it with the lid closed."
            Log.app.error("lid guard did not start: \(error.localizedDescription, privacy: .public)")
            return
        }
        // Only the guard may hold the reading end, or its input would never close.
        try? input.fileHandleForReading.close()
        // Writing to a guard that has died must fail, not end the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        guardian = process
        line = input
        holdsLid = true
        UserDefaults.standard.set(true, forKey: Self.leftOnKey)
    }

    private func endGuard() {
        guard let ending = guardian else { return }
        guardian = nil
        holdsLid = false
        // The guard takes the setting back when its input closes. That is waited for, so that
        // it cannot undo what the next one sets.
        try? line?.fileHandleForWriting.close()
        line = nil
        ending.waitUntilExit()
        UserDefaults.standard.set(false, forKey: Self.leftOnKey)
    }

    private func turnOff(because stop: LidRule.Stop?) {
        guard isOn else { return }
        isOn = false
        unwatch()
        clock?.cancel()
        (clock, endsAt) = (nil, nil)
        endGuard()
        holdScreen(false)
        IOPMAssertionRelease(awake)
        awake = 0
        note = stop.map(Self.words)
        if let note { onStopped?(note) }
        Log.app.notice("keep awake off")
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

extension LidSwitch {
    /// The state in a few words, for the panels.
    var words: String {
        if let note { return note }
        guard isOn else { return "Sleeps as usual" }
        let until = endsAt.map { " until \($0.formatted(date: .omitted, time: .shortened))" } ?? ""
        return (holdsLid ? "Lid closed too" : "Lid open only") + until
    }
}
