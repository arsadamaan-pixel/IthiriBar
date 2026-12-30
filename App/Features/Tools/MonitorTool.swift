// Adapted from MonitorControl, MIT, © MonitorControl contributors
import AppKit
import IOKit
import Observation
import IthiriBarKit

/// Brightness of the external monitors, over the cable where the monitor answers (DDC), else
/// by darkening the picture.
@Observable
final class MonitorTool {
    struct Display: Identifiable {
        let id: CGDirectDisplayID
        let name: String
        var brightness: Double
        let isSoftware: Bool
    }
    private(set) var displays: [Display] = []
    @ObservationIgnored private let worker = MonitorDDC()
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored var isPanelVisible = false
    @ObservationIgnored private var dimmed = false
    @ObservationIgnored private var generation = 0

    init() {
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                // Closed, only a picture it has darkened concerns it.
                guard let self, self.isPanelVisible || self.dimmed else { return }
                self.refresh()
            }
        }
    }

    func refresh() {
        generation += 1
        let generation = generation
        let old = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0) })
        let screens = NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, CGDisplayIsBuiltin(id) == 0 else { return nil }
            return (id, screen.localizedName)
        }
        worker.refresh(screens.map(\.0)) { [weak self] hardware in
            Task { @MainActor in
                guard let self, self.generation == generation else { return }
                // Taken back only when a display has come or gone: else the picture would flash.
                if self.dimmed, Set(old.keys) != Set(screens.map(\.0)) {
                    CGDisplayRestoreColorSyncSettings()
                    self.dimmed = false
                }
                self.displays = screens.map { id, name in
                    let value = hardware[id] ?? old[id]?.brightness ?? 1
                    return Display(id: id, name: name, brightness: value, isSoftware: hardware[id] == nil)
                }
                for display in self.displays where display.isSoftware && old[display.id] != nil && display.brightness < 1 {
                    self.applySoftware(display.brightness, id: display.id)
                }
            }
        }
    }

    func set(_ value: Double, for id: CGDirectDisplayID) {
        guard value.isFinite, let index = displays.firstIndex(where: { $0.id == id }) else { return }
        let software = displays[index].isSoftware
        let value = min(1, max(software ? 0.2 : 0.05, value))
        displays[index].brightness = value
        if software { applySoftware(value, id: id) } else { worker.set(value, id: id) }
    }

    func restore() {
        guard dimmed else { return }
        CGDisplayRestoreColorSyncSettings()
        dimmed = false
        for index in displays.indices where displays[index].isSoftware { displays[index].brightness = 1 }
    }

    private func applySoftware(_ value: Double, id: CGDirectDisplayID) {
        let level = CGGammaValue(min(1, max(0.2, value)))
        if CGSetDisplayTransferByFormula(id, 0, level, 1, 0, level, 1, 0, level, 1) == .success, value < 1 { dimmed = true }
    }

    isolated deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
}

nonisolated private final class MonitorDDC: @unchecked Sendable {
    private typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> kern_return_t
    private typealias Info = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?
    private struct Candidate {
        let uuid: String
        let location: String
        let name: String
        let serial: Int64
        let service: CFTypeRef
    }
    private let queue = DispatchQueue(label: "IthiriBar.MonitorDDC")
    private var services: [CGDirectDisplayID: (CFTypeRef, UInt16)] = [:]
    private var pending: [CGDirectDisplayID: Double] = [:]
    private var scheduled = false
    private let create: Create? = MonitorDDC.symbol("IOAVServiceCreateWithService", framework: "/System/Library/Frameworks/IOKit.framework/IOKit")
    private let read: Transfer? = MonitorDDC.symbol("IOAVServiceReadI2C", framework: "/System/Library/Frameworks/IOKit.framework/IOKit")
    private let write: Transfer? = MonitorDDC.symbol("IOAVServiceWriteI2C", framework: "/System/Library/Frameworks/IOKit.framework/IOKit")
    private let info: Info? = MonitorDDC.symbol("CoreDisplay_DisplayCreateInfoDictionary", framework: "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay")

    private static func symbol<T>(_ name: String, framework: String) -> T? {
        guard let handle = dlopen(framework, RTLD_LAZY), let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }

    func refresh(_ ids: [CGDirectDisplayID], completion: @escaping @Sendable ([CGDirectDisplayID: Double]) -> Void) {
        queue.async {
            self.services = [:]
            self.pending = [:]
            guard let create = self.create, let read = self.read, let write = self.write, let info = self.info else { completion([:]); return }
            let candidates = self.candidates(create: create)
            var scores: [CGDirectDisplayID: [Int]] = [:]
            for id in ids {
                let dictionary = info(id)?.takeRetainedValue() as? [String: Any] ?? [:]
                scores[id] = candidates.map { self.score($0, info: dictionary) }
            }
            var values: [CGDirectDisplayID: Double] = [:]
            for id in ids {
                guard let row = scores[id], let best = row.max(), best >= 2,
                      row.filter({ $0 == best }).count == 1, let index = row.firstIndex(of: best),
                      ids.filter({ (scores[$0]?[index] ?? 0) == best }).count == 1,
                      !ids.contains(where: { (scores[$0]?[index] ?? 0) > best }) else { continue }
                let service = candidates[index].service
                usleep(60000)
                var request = DDCMessage.read()
                let sent = request.withUnsafeMutableBytes { write(service, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
                usleep(60000)
                var reply = [UInt8](repeating: 0, count: 11)
                let received = reply.withUnsafeMutableBytes { read(service, 0x37, 0, $0.baseAddress!, UInt32($0.count)) }
                guard sent == 0, received == 0, let parsed = DDCMessage.parse(reply) else { continue }
                self.services[id] = (service, parsed.maximum)
                values[id] = Double(parsed.current) / Double(parsed.maximum)
            }
            completion(values)
        }
    }

    func set(_ value: Double, id: CGDirectDisplayID) {
        queue.async {
            self.pending[id] = value
            guard !self.scheduled else { return }
            self.scheduled = true
            self.queue.asyncAfter(deadline: .now() + .milliseconds(60)) { self.flush() }
        }
    }

    private func flush() {
        guard let (id, value) = pending.first else { scheduled = false; return }
        pending[id] = nil
        if let (service, maximum) = services[id], let write {
            var packet = DDCMessage.write(UInt16((value * Double(maximum)).rounded()))
            _ = packet.withUnsafeMutableBytes { write(service, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
        }
        queue.asyncAfter(deadline: .now() + .milliseconds(60)) { self.flush() }
    }

    private func candidates(create: Create) -> [Candidate] {
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        defer { IOObjectRelease(root) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(root, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [Candidate] = []
        var uuid = "", location = "", name = ""
        var serial: Int64 = 0
        while true {
            let entry = IOIteratorNext(iterator)
            if entry == 0 { break }
            defer { IOObjectRelease(entry) }
            var buffer = [CChar](repeating: 0, count: 128)
            guard IORegistryEntryGetName(entry, &buffer) == KERN_SUCCESS else { continue }
            let entryName = String(cString: buffer)
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, IOOptionBits(kIORegistryIterateRecursively))?.takeRetainedValue()
            }
            if entryName == "AppleCLCD2" || entryName == "IOMobileFramebufferShim" {
                uuid = property("EDID UUID") as? String ?? ""
                var path = [CChar](repeating: 0, count: 512)
                location = IORegistryEntryGetPath(entry, kIOServicePlane, &path) == KERN_SUCCESS ? String(cString: path) : ""
                let attributes = (property("DisplayAttributes") as? [String: Any])?["ProductAttributes"] as? [String: Any] ?? [:]
                name = attributes["ProductName"] as? String ?? ""
                serial = attributes["SerialNumber"] as? Int64 ?? 0
            } else if entryName == "DCPAVServiceProxy", property("Location") as? String == "External", let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() {
                result.append(Candidate(uuid: uuid, location: location, name: name, serial: serial, service: service))
            }
        }
        return result
    }

    private func score(_ candidate: Candidate, info: [String: Any]) -> Int {
        var score = 0
        if !candidate.location.isEmpty, candidate.location == info["IODisplayLocation"] as? String { score += 10 }
        if !candidate.name.isEmpty, let names = info["DisplayProductName"] as? [String: String], names.values.contains(where: { $0.lowercased() == candidate.name.lowercased() }) { score += 1 }
        if candidate.serial != 0, candidate.serial == info["DisplaySerialNumber"] as? Int64 { score += 1 }
        if let vendor = info["DisplayVendorID"] as? Int, let product = info["DisplayProductID"] as? Int,
           let year = info["DisplayYearOfManufacture"] as? Int, let week = info["DisplayWeekOfManufacture"] as? Int,
           let width = info["DisplayHorizontalImageSize"] as? Int, let height = info["DisplayVerticalImageSize"] as? Int {
            let parts = [(String(format: "%04X", vendor & 0xffff), 0), (String(format: "%02X%02X", product & 255, (product >> 8) & 255), 4), (String(format: "%02X%02X", week & 255, (year - 1990) & 255), 19), (String(format: "%02X%02X", (width / 10) & 255, (height / 10) & 255), 30)]
            let chars = Array(candidate.uuid.uppercased())
            for (part, offset) in parts where part != "0000" && chars.count >= offset + 4 {
                if String(chars[offset..<(offset + 4)]) == part { score += 1 }
            }
        }
        return score
    }
}
