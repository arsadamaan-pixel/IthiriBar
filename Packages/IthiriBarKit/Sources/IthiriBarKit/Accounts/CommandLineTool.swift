import Foundation

/// Runs a provider's own command line tool and collects what it prints. The tool keeps its
/// sign-in to itself: this app never sees it.
public struct CommandLineTool: Sendable {
    public let url: URL

    /// Where the installers put these tools. An app opened from Finder does not get the
    /// shell's PATH, so the places are named here.
    static let folders = [".local/bin", ".codex/bin", ".claude/local", ".bun/bin", ".npm-global/bin"]
        .map { HomeDirectory.url.appendingPathComponent($0).path } + ["/opt/homebrew/bin", "/usr/local/bin"]

    public init?(named name: String) {
        guard let path = Self.folders.map({ "\($0)/\(name)" })
            .first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        url = URL(fileURLWithPath: path)
    }

    init(url: URL) { self.url = url }

    enum Failure: Error, Equatable {
        case notStarted, timedOut
        /// Nothing but this on the error output. For telling the kind of problem; never kept.
        case failed(String)
    }

    /// The tool's output. `input` is written once it runs; `isComplete` stops a tool that
    /// would otherwise stay open (a server) as soon as its answer is in.
    func run(_ arguments: [String], input: Data? = nil, timeout: TimeInterval = 45,
             until isComplete: @escaping @Sendable (Data) -> Bool = { _ in false }) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            // A thread of its own: the wait blocks, and must not take one of Swift's.
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result {
                    try runBlocking(arguments, input: input, timeout: timeout, until: isComplete)
                })
            }
        }
    }

    private func runBlocking(_ arguments: [String], input: Data?, timeout: TimeInterval,
                             until isComplete: (Data) -> Bool) throws -> Data {
        let process = Process(), output = Pipe(), errors = Pipe(), stdin = Pipe()
        process.executableURL = url
        process.arguments = arguments
        // A folder with no project in it, so the tool picks up nobody's project settings.
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.environment = [
            "HOME": HomeDirectory.url.path, "USER": NSUserName(), "LOGNAME": NSUserName(),
            "PATH": (Self.folders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":"),
            "TMPDIR": NSTemporaryDirectory(), "LANG": "en_US.UTF-8", "TERM": "dumb", "NO_COLOR": "1",
        ]
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = stdin
        // A tool that quits early must not take this app with it.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        do { try process.run() } catch { throw Failure.notStarted }
        // Foundation starts a tool as the leader of its own group, so its helpers can go with it.
        let group = getpgid(process.processIdentifier) == process.processIdentifier ? process.processIdentifier : nil
        defer {
            stop(process)
            if let group { kill(-group, SIGKILL) }
        }
        if let input {
            try? stdin.fileHandleForWriting.write(contentsOf: input)
        } else {
            try? stdin.fileHandleForWriting.close()
        }

        let descriptor = output.fileHandleForReading.fileDescriptor
        var errorDescriptor = errors.fileHandleForReading.fileDescriptor
        var complaint = Data()
        let deadline = Date(timeIntervalSinceNow: timeout)
        var data = Data(), buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let left = deadline.timeIntervalSinceNow
            guard left > 0 else { throw Failure.timedOut }
            var waiting = [pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0),
                           pollfd(fd: errorDescriptor, events: Int16(POLLIN), revents: 0)]
            guard poll(&waiting, 2, Int32(min(left, 1) * 1000)) > 0 else { continue }
            // Always emptied, or a talkative tool would wait for room; only the start is kept.
            if waiting[1].revents != 0 {
                let count = read(errorDescriptor, &buffer, buffer.count)
                if count > 0 { complaint.append(contentsOf: buffer[0..<count].prefix(max(0, 16 * 1024 - complaint.count))) }
                // poll ignores a negative descriptor.
                if count <= 0 { errorDescriptor = -1 }
                continue
            }
            guard waiting[0].revents != 0 else { continue }
            let count = read(descriptor, &buffer, buffer.count)
            guard count > 0 else {
                if data.isEmpty, !complaint.isEmpty { throw Failure.failed(String(decoding: complaint, as: UTF8.self)) }
                return data
            }
            data.append(contentsOf: buffer[0..<count])
            if isComplete(data) { return data }
        }
    }

    /// Asks, then insists: a tool that ignores the request must not pile up behind the app.
    private func stop(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        for _ in 0..<20 where process.isRunning { usleep(50_000) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }
}
