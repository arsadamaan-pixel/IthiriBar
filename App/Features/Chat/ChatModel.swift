import AppKit
import WebKit
import Observation
import IthiriBarKit

/// Google Chat in Google's own page, one private browser for each of the user's accounts, kept
/// open out of sight. What the page announces is caught as it would show a notification;
/// nothing of it is saved or logged, and the app itself never writes an answer.
@Observable
final class ChatModel: NSObject, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    struct Account: Codable, Identifiable {
        let id: UUID
        var name: String
    }
    enum State { case loading, signedOut, ready, unavailable }

    private(set) var accounts: [Account] = []
    private(set) var notes: [UUID: [ChatNote]] = [:]
    var openID: UUID?
    @ObservationIgnored var onNote: ((Account, ChatNote) -> Void)?
    @ObservationIgnored private var pages: [UUID: WKWebView] = [:]
    private var states: [UUID: State] = [:]
    private var titles: [UUID: String] = [:]
    @ObservationIgnored private var observations: [UUID: NSKeyValueObservation] = [:]
    @ObservationIgnored private var retries: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var windows: [UUID: NSWindow] = [:]
    @ObservationIgnored private var started = false
    /// By way of the sign-in, which lets a signed-in account straight through: Chat's own address
    /// shows an advertisement to one that is not.
    private static let url = URL(string: "https://accounts.google.com/ServiceLogin?continue=https://chat.google.com/")!
    private static let key = "chatAccounts"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.key), let saved = try? JSONDecoder().decode([Account].self, from: data) {
            accounts = saved
        }
    }

    func start() {
        guard !started else { return }
        started = true
        for account in accounts { makePage(account.id) }
    }

    /// Closes the pages; the accounts stay signed in.
    func stop() {
        guard started else { return }
        started = false
        accounts.forEach { close($0.id) }
    }

    @discardableResult
    func add(name: String) -> UUID {
        let account = Account(id: UUID(), name: name)
        accounts.append(account)
        save()
        if started { makePage(account.id) }
        return account.id
    }

    /// Another account, straight to Google's sign-in; its name can be changed in Settings.
    func addAndSignIn(name: String = "") {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let free = (1...).lazy.map { "Account \($0)" }.first { name in !self.accounts.contains { $0.name == name } }
        signIn(add(name: name.isEmpty ? free ?? "Account" : name))
    }

    func rename(_ id: UUID, name: String) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[index].name = name
        save()
    }

    private func close(_ id: UUID) {
        windows.removeValue(forKey: id)?.close()
        retries.removeValue(forKey: id)?.cancel()
        observations.removeValue(forKey: id)?.invalidate()
        if let page = pages.removeValue(forKey: id) {
            page.stopLoading()
            page.configuration.userContentController.removeScriptMessageHandler(forName: "chatNote")
            page.removeFromSuperview()
        }
        notes[id] = nil
        states[id] = nil
        titles[id] = nil
        if openID == id { openID = nil }
    }

    func remove(_ id: UUID) {
        close(id)
        accounts.removeAll { $0.id == id }
        save()
        Task {
            // Refused as long as the closed page still holds its data.
            for _ in 0..<50 {
                if (try? await WKWebsiteDataStore.remove(forIdentifier: id)) != nil { return }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func state(of id: UUID) -> State { states[id] ?? .loading }
    func unread(of id: UUID) -> Int? { titles[id].flatMap(ChatPage.unread(fromTitle:)) }
    func markRead(_ id: UUID) { notes[id] = [] }
    func view(for id: UUID) -> WKWebView? { pages[id] }
    func openInBrowser(_ id: UUID) { NSWorkspace.shared.open(ChatPage.address(forAccount: accounts.first { $0.id == id }?.name ?? "")) }

    /// Tells Google's page that its own announcement was clicked: it then opens that chat.
    func choose(_ note: ChatNote, of id: UUID) {
        guard let key = note.key else { return }
        pages[id]?.callAsyncJavaScript("window.ithiriBarClick?.(key)", arguments: ["key": key], in: nil, in: .page)
    }

    func signIn(_ id: UUID) {
        // With the notch off no page is open yet.
        if pages[id] == nil, accounts.contains(where: { $0.id == id }) { makePage(id) }
        guard let page = pages[id] else { return }
        if let window = windows[id] {
            AppActivation.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        page.removeFromSuperview()
        page.pageZoom = 1
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 480), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Sign in to Google Chat"
        window.isReleasedWhenClosed = false
        window.contentView = page
        window.delegate = self
        window.center()
        windows[id] = window
        AppActivation.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, let id = windows.first(where: { $0.value === window })?.key else { return }
        window.contentView = nil
        windows[id] = nil
    }

    private func save() {
        if let data = try? JSONEncoder().encode(accounts) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    private func makePage(_ id: UUID) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: id)
        // Google Chat turns a browser away that does not name itself. This is Safari's own engine, which has macOS's version.
        let system = ProcessInfo.processInfo.operatingSystemVersion
        config.applicationNameForUserAgent = "Version/\(system.majorVersion).\(system.minorVersion) Safari/605.1.15"
        config.userContentController.add(WeakChatHandler(self, id: id), name: "chatNote")
        config.userContentController.addUserScript(WKUserScript(source: Self.script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 820, height: 480), configuration: config)
        page.navigationDelegate = self
        page.uiDelegate = self
        pages[id] = page
        states[id] = .loading
        observations[id] = page.observe(\.title, options: [.initial, .new]) { [weak self] page, _ in
            Task { @MainActor in self?.titles[id] = page.title }
        }
        page.load(URLRequest(url: Self.url))
    }

    private static func isChat(_ url: URL) -> Bool {
        url.scheme == "https" && (url.host() == "chat.google.com" || url.host() == "mail.google.com" && url.path().hasPrefix("/chat"))
    }

    private func id(for page: WKWebView) -> UUID? { pages.first { $0.value === page }?.key }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == false { return ["https", "about", "blob"].contains(url.scheme) ? .allow : .cancel }
        if action.navigationType == .linkActivated, windows.values.allSatisfy({ $0.contentView !== webView }), !Self.isChat(url) {
            if url.scheme == "https" { NSWorkspace.shared.open(url) }
            return .cancel
        }
        if GoogleAddress.isGoogle(url) { return .allow }
        guard url.scheme == "https" else { return .cancel }
        if let id = id(for: webView), windows[id] != nil { return .allow }
        return .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let id = id(for: webView), let url = webView.url, url.scheme == "https" else { return }
        retries.removeValue(forKey: id)?.cancel()
        if url.host() == "accounts.google.com" { states[id] = .signedOut }
        else if Self.isChat(url) {
            states[id] = .ready
            windows[id]?.close()
        } else { states[id] = .loading }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        if let id = id(for: webView) { states[id] = .loading }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(webView) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(webView) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    private func failed(_ page: WKWebView) {
        guard let id = id(for: page) else { return }
        states[id] = .unavailable
        retries[id]?.cancel()
        retries[id] = Task { [weak self, weak page] in
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled, let self, let page, self.pages[id] === page else { return }
            page.load(URLRequest(url: Self.url))
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = action.request.url, url.scheme == "https" else { return nil }
        // Another window for the sign-in gets this one; a document or a call goes to the browser.
        if Self.isChat(url) || GoogleAddress.isGoogle(url) && url.host()?.hasPrefix("accounts.") == true {
            webView.load(action.request)
        } else { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.begin { result in completionHandler(result == .OK ? panel.urls : nil) }
    }

    fileprivate func receive(_ message: WKScriptMessage, id: UUID) {
        let origin = message.frameInfo.securityOrigin
        guard origin.protocol == "https", let url = URL(string: "https://\(origin.host)"), GoogleAddress.isGoogle(url),
              let body = message.body as? [String: Any], let title = body["title"] as? String, let text = body["body"] as? String,
              let account = accounts.first(where: { $0.id == id }) else { return }
        let note = ChatNote(title: title, text: text, key: message.frameInfo.isMainFrame ? body["key"] as? Int : nil)
        notes[id, default: []].insert(note, at: 0)
        if notes[id, default: []].count > 20 { notes[id]?.removeLast() }
        if openID != id { onNote?(account, note) }
    }

    private static let script = """
    (() => {
      const send = (title, options, key) => window.webkit.messageHandlers.chatNote.postMessage({title: String(title), body: String(options?.body ?? ''), key});
      const shown = new Map();
      let last = 0;
      window.ithiriBarClick = key => {
        const note = shown.get(key), event = new Event('click', {cancelable: true});
        if (note) { note.dispatchEvent(event); note.onclick?.(event); }
      };
      class ChatNotification extends EventTarget {
        static permission = 'granted';
        static requestPermission(callback) { if (callback) callback('granted'); return Promise.resolve('granted'); }
        constructor(title, options) {
          super();
          this.title = String(title); this.body = String(options?.body ?? ''); this.data = options?.data; this.tag = options?.tag ?? '';
          this.onclick = null;
          shown.set(++last, this);
          shown.delete(last - 20);
          send(title, options, last);
        }
        close() {}
      }
      window.Notification = ChatNotification;
      if (window.ServiceWorkerRegistration) ServiceWorkerRegistration.prototype.showNotification = function(title, options) { send(title, options); return Promise.resolve(); };
    })();
    """
}

private final class WeakChatHandler: NSObject, WKScriptMessageHandler {
    weak var owner: ChatModel?
    let id: UUID
    init(_ owner: ChatModel, id: UUID) { self.owner = owner; self.id = id }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        owner?.receive(message, id: id)
    }
}
