import Foundation
import Observation
import IthiriBarKit

/// Whether the user's smart home answers at the address they entered and, where its server
/// tells so, whether the home works.
@Observable
final class HomeModel {
    enum Reach { case off, reading, reached, notReached }
    var addresses: [String] = [] { didSet { if addresses != oldValue { reset() } } }
    var isPanelVisible = false { didSet { if isPanelVisible != oldValue { reschedule() } } }
    var announces = false { didSet { if announces != oldValue { reschedule() } } }
    var onTransition: ((HomeWatch.Transition, HomeStatus) -> Void)?
    private(set) var reach: Reach = .off
    /// What the server says of the home; nil when it only answers.
    private(set) var status: HomeStatus?
    /// The home's own page, at the address that answered last.
    var page: URL? { (preferred ?? candidates.first).flatMap { HomeServer.endpoint($0, "/") } }
    private var preferred: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var watch = HomeWatch()

    private var candidates: [String] { addresses.filter { HomeServer.endpoint($0, "/") != nil } }

    private func reset() {
        preferred = nil; status = nil; reach = .off
        watch = HomeWatch()
        reschedule()
    }

    private func reschedule() {
        task?.cancel()
        guard !candidates.isEmpty, isPanelVisible || announces else { reach = .off; return }
        if reach == .off { reach = .reading }
        task = Task {
            while !Task.isCancelled {
                if !AgentsModel.isDisplayAsleep { await look() }
                // Opening the panel starts this loop anew, so a closed one may sleep long.
                try? await Task.sleep(for: .seconds(isPanelVisible ? 10 : 60))
            }
        }
    }

    private func look() async {
        for address in (preferred.map { [$0] } ?? []) + candidates.filter({ $0 != preferred }) {
            let answer = await Self.ask(address)
            guard !Task.isCancelled else { return }
            guard let answer else { continue }
            preferred = address
            reach = .reached
            status = answer.status
            if let status, let transition = watch.observe(status.state), announces { onTransition?(transition, status) }
            return
        }
        reach = .notReached
        status = nil
        _ = watch.observe(nil)
    }

    func test(_ address: String) async -> Bool { await Self.ask(address) != nil }

    private struct Answer { let status: HomeStatus? }

    /// Nil when nothing answers. Any web server counts as an answer; one without the state is only "connected".
    private static func ask(_ address: String) async -> Answer? {
        guard let url = HomeServer.endpoint(address, "/api/status"), let data = await read(url) else { return nil }
        return Answer(status: try? JSONDecoder().decode(HomeStatus.self, from: data))
    }

    /// Nil without an answer, or when the server says that it fails; empty when it has no such page.
    nonisolated private static func read(_ url: URL) async -> Data? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 4
        configuration.timeoutIntervalForResource = 4
        let session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(from: url)
            guard let response = response as? HTTPURLResponse, response.statusCode < 500 else { return nil }
            guard response.statusCode == 200, response.expectedContentLength <= 256 * 1024 else { return Data() }
            var data = Data()
            for try await byte in bytes {
                guard data.count < 256 * 1024 else { return Data() }
                data.append(byte)
            }
            return data
        } catch { return nil }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}
