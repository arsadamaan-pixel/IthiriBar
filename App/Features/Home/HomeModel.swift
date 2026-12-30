import Foundation
import Observation
import IthiriBarKit

@Observable
final class HomeModel {
    enum Reach { case off, reading, reached, notReached }
    var addresses: [String] = [] { didSet { if addresses != oldValue { reset() } } }
    var isPanelVisible = false { didSet { if isPanelVisible != oldValue { reschedule() } } }
    var announces = false { didSet { if announces != oldValue { reschedule() } } }
    var onTransition: ((HomeWatch.Transition, HomeStatus) -> Void)?
    private(set) var reach: Reach = .off
    private(set) var status: HomeStatus?
    private(set) var lights: HomeLights?
    private(set) var week: HomeWeek?
    private(set) var rooms: [HomeRoom]?
    private(set) var page: URL?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var watch = HomeWatch()
    @ObservationIgnored private var preferred: String?
    @ObservationIgnored private var planAsked = false
    @ObservationIgnored private var generation = 0

    private func reset() {
        generation += 1
        task?.cancel()
        preferred = nil; page = nil; status = nil; lights = nil; week = nil; rooms = nil; planAsked = false
        watch = HomeWatch()
        reschedule()
    }
    private func reschedule() {
        task?.cancel()
        let candidates = addresses.filter { HomeServer.endpoint($0, "/api/status") != nil }
        guard !candidates.isEmpty, isPanelVisible || announces else { reach = .off; lights = nil; return }
        let version = generation
        task = Task {
            var lastStatus = Date.distantPast, lastLights = Date.distantPast
            var askedWeek = false
            while !Task.isCancelled, version == generation {
                if !AgentsModel.isDisplayAsleep {
                    let now = Date()
                    if now.timeIntervalSince(lastStatus) >= (isPanelVisible ? 30 : 60) {
                        lastStatus = now
                        if status == nil { reach = .reading }
                        if let result: HomeStatus = await fetch("/api/status", addresses: candidates), !Task.isCancelled, version == generation {
                            status = result; reach = .reached
                            if let transition = watch.observe(result.state), announces { onTransition?(transition, result) }
                        } else if !Task.isCancelled, version == generation {
                            reach = .notReached; lights = nil; _ = watch.observe(nil)
                        }
                    }
                    guard !Task.isCancelled, version == generation else { return }
                    if isPanelVisible, reach == .reached {
                        if !askedWeek {
                            askedWeek = true
                            let result: HomeWeek? = await fetch("/api/health", addresses: candidates)
                            guard !Task.isCancelled, version == generation else { return }
                            week = result
                        }
                        if !planAsked {
                            planAsked = true
                            let result: [HomeRoom]? = await fetch("/api/plan", addresses: candidates)
                            guard !Task.isCancelled, version == generation else { return }
                            rooms = result
                        }
                        if now.timeIntervalSince(lastLights) >= 5 {
                            lastLights = now
                            let result: HomeLights? = await fetch("/api/home", addresses: candidates)
                            guard !Task.isCancelled, version == generation else { return }
                            lights = result
                        }
                    }
                }
                // Opening the panel starts this loop anew, so a closed one may sleep long.
                try? await Task.sleep(for: .seconds(isPanelVisible ? 1 : 20))
            }
        }
    }
    func test(_ address: String) async -> Bool {
        guard let url = HomeServer.endpoint(address, "/api/status"), let data = await Self.read(url) else { return false }
        return (try? JSONDecoder().decode(HomeStatus.self, from: data)) != nil
    }
    private func fetch<T: Decodable>(_ path: String, addresses: [String]) async -> T? {
        let ordered = (preferred.map { [$0] } ?? []) + addresses.filter { $0 != preferred }
        for address in ordered {
            guard !Task.isCancelled, let url = HomeServer.endpoint(address, path), let data = await Self.read(url),
                  let result = try? JSONDecoder().decode(T.self, from: data) else { continue }
            guard !Task.isCancelled else { return nil }
            preferred = address
            page = HomeServer.endpoint(address, "/")
            return result
        }
        return nil
    }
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
            guard let response = response as? HTTPURLResponse, response.statusCode == 200,
                  response.expectedContentLength <= 256 * 1024 else { return nil }
            var data = Data()
            for try await byte in bytes {
                guard data.count < 256 * 1024 else { return nil }
                data.append(byte)
            }
            return data
        } catch { return nil }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}
