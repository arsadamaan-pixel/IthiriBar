import AppKit
import Observation
import IthiriBarKit

@Observable
final class TailscaleTool {
    enum State { case missing, reading, ready(TailscaleStatus), failed }
    private(set) var state: State = .missing
    private(set) var problem: String?
    /// What it was just told to become, until it is so.
    private(set) var isTurning: Bool?
    nonisolated private static let executable = "/Applications/Tailscale.app/Contents/MacOS/Tailscale"

    func refresh() async {
        guard FileManager.default.isExecutableFile(atPath: Self.executable) else { state = .missing; return }
        // What is known stays on screen while it is read again.
        if case .ready = state {} else { state = .reading }
        guard let data = await Self.run(["status", "--json"]), let status = TailscaleStatus(data: data) else {
            state = .failed
            return
        }
        state = .ready(status)
    }
    static func openApp() { NSWorkspace.shared.open(URL(filePath: "/Applications/Tailscale.app")) }

    func turn(on: Bool) async {
        guard isTurning == nil else { return }
        isTurning = on
        defer { isTurning = nil }
        await change([on ? "up" : "down"])
        // It says "Starting" for a moment.
        for _ in 0..<10 where problem == nil && !isSettled(on: on) {
            try? await Task.sleep(for: .milliseconds(500))
            await refresh()
        }
    }

    private func isSettled(on: Bool) -> Bool {
        guard case .ready(let status) = state else { return false }
        return switch status.state {
        case .connected: on
        case .stopped: !on
        case .signedOut: true
        case .other: false
        }
    }

    func setExitNode(_ address: String?) async { await change(["set", "--exit-node=\(address ?? "")"]) }
    private func change(_ arguments: [String]) async {
        let succeeded = await Self.run(arguments) != nil
        await refresh()
        problem = succeeded ? nil : "Tailscale could not complete the command."
    }

    nonisolated private static func run(_ arguments: [String]) async -> Data? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process(), output = Pipe()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                var environment = ProcessInfo.processInfo.environment
                environment["TAILSCALE_BE_CLI"] = "1"
                process.environment = environment
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { continuation.resume(returning: nil); return }
                let fd = output.fileHandleForReading.fileDescriptor
                let deadline = Date().addingTimeInterval(5)
                var data = Data(), bytes = [UInt8](repeating: 0, count: 8192)
                while Date() < deadline {
                    var poller = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                    if poll(&poller, 1, 100) > 0 {
                        let count = read(fd, &bytes, bytes.count)
                        if count <= 0 { break }
                        data.append(contentsOf: bytes.prefix(count))
                    }
                }
                // The output ends a moment before the program does.
                while process.isRunning, Date() < deadline { usleep(10_000) }
                if process.isRunning { process.terminate(); kill(process.processIdentifier, SIGKILL) }
                process.waitUntilExit()
                continuation.resume(returning: process.terminationStatus == 0 ? data : nil)
            }
        }
    }
}
