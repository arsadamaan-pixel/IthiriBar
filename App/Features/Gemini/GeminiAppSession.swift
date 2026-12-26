import AppKit
import OSLog
import WebKit
import IthiriBarKit

/// The Gemini app shows its limits only on its own web page, so the app keeps a browser of
/// its own for that one page. The user signs in to Google in it, in a window they can see;
/// afterwards the page is loaded again out of sight. Only the usage page's text is read:
/// never the sign-in pages, never a cookie.
final class GeminiAppSession: NSObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    var onReading: ((Reading) -> Void)?
    var onDisconnect: (() -> Void)?

    /// Set once the usage page has been read. Until then Google is not contacted.
    private(set) var isConnected: Bool {
        get { UserDefaults.standard.bool(forKey: "geminiConnected") }
        set { UserDefaults.standard.set(newValue, forKey: "geminiConnected") }
    }

    /// Apart from every other app's web data, so disconnecting clears exactly this.
    private static let storeID = UUID(uuidString: "6E1D3C52-9B0F-4C7A-8E55-1F2A7C94D0B3")!
    private let page = Agent.geminiApp.usagePage
    private var webView: WKWebView?
    private var window: NSWindow?
    private var signInWatch: Task<Void, Never>?

    // MARK: Reading

    func read() async -> Result<Reading, AccountUsage.Problem> {
        guard isConnected else { return .failure(.needsGoogleSignIn) }
        // The user is looking at the page; what it says will come from there.
        guard window == nil else { return .failure(.needsGoogleSignIn) }
        let webView = makeWebView()
        self.webView = webView
        defer { if window == nil { self.webView = nil } }
        webView.load(URLRequest(url: page))
        for _ in 0..<30 {
            try? await Task.sleep(for: .seconds(1))
            let reading = await reading(in: webView)
            // Disconnected meanwhile: what this page says is no longer wanted.
            guard isConnected else { return .failure(.needsGoogleSignIn) }
            if let reading { return .success(reading) }
            if webView.url?.host() == "accounts.google.com" { return .failure(.needsGoogleSignIn) }
        }
        return .failure(.unreadable)
    }

    /// The page's limits, or nil. Nothing is read from any other address.
    private func reading(in webView: WKWebView) async -> Reading? {
        guard webView.url?.scheme == "https", webView.url?.host() == page.host(), webView.url?.path() == page.path(),
              let text = try? await webView.evaluateJavaScript("document.body.innerText") as? String else { return nil }
        return GeminiAppReader.reading(fromPage: text)
    }

    // MARK: Signing in

    func signIn() {
        if let window {
            AppActivation.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let webView = makeWebView()
        self.webView = webView
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 720),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Sign in to Google for Gemini limits"
        window.isReleasedWhenClosed = false
        window.contentView = webView
        window.delegate = self
        window.center()
        self.window = window
        AppActivation.activate()
        window.makeKeyAndOrderFront(nil)
        webView.load(URLRequest(url: page))
        signInWatch = Task { [weak self] in
            var sawSignIn = false
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, let webView = self.webView, self.window != nil else { return }
                if let reading = await self.reading(in: webView) {
                    self.isConnected = true
                    self.window?.close()
                    self.onReading?(reading)
                    return
                }
                // Google sends some sign-ins on to the chat page; go back for the limits.
                let host = webView.url?.host()
                if host == "accounts.google.com" { sawSignIn = true }
                if sawSignIn, host == self.page.host(), !webView.isLoading, webView.url?.path() != self.page.path() {
                    sawSignIn = false
                    webView.load(URLRequest(url: self.page))
                }
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        signInWatch?.cancel()
        signInWatch = nil
        window = nil
        webView = nil
    }

    /// Signs this app's own browser out by deleting everything it stored.
    func disconnect() {
        window?.close()
        isConnected = false
        Task {
            // A page still open could store something again after the deletion.
            while webView != nil { try? await Task.sleep(for: .milliseconds(100)) }
            await WKWebsiteDataStore(forIdentifier: Self.storeID)
                .removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
            onDisconnect?()
        }
    }

    // MARK: The browser

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: Self.storeID)
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 720), configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        return webView
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == false { return ["https", "about", "blob"].contains(url.scheme) ? .allow : .cancel }
        return Self.isGoogle(url) ? .allow : .cancel
    }

    /// Google's own sites, which its sign-in passes through: google.com, a country's
    /// accounts.google.*, and YouTube's account page.
    // shortcut: a work account that signs in at its company's own site is stopped here, add the site if someone needs it.
    private static func isGoogle(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        return host == "google.com" || host.hasSuffix(".google.com") || host == "accounts.youtube.com"
            || host.wholeMatch(of: /accounts\.google\.(?:[a-z]{2}|com?\.[a-z]{2})/) != nil
    }

    /// A page that asks for a second window gets this one.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        webView.load(action.request)
        return nil
    }
}
