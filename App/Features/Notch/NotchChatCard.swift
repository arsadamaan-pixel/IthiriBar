import SwiftUI
import WebKit
import IthiriBarKit

/// The unread chats of the user's Google accounts. What stands here came from Google's own
/// page as its notifications; nothing of it is kept.
struct ChatCard: View {
    struct Account: Identifiable {
        enum State { case loading, ready, unavailable }
        let id: UUID
        let name: String
        let state: State
        let unread: Int?
    }

    struct Line: Identifiable {
        let id: UUID
        let account: UUID
        let title: String
        let text: String
        let at: Date
    }

    struct Content {
        let accounts: [Account]
        let lines: [Line]
        /// The account, and the chat announced by that line.
        var onOpen: (UUID, UUID?) -> Void = { _, _ in }
        var onBrowser: (UUID) -> Void = { _ in }
    }

    let chat: Content
    let now: Date
    let ink: OrbitInk

    /// The chosen account's id; empty is "All".
    @AppStorage("chatChoice") private var choice = ""

    private var chosen: Account? { chat.accounts.first { $0.id.uuidString == choice } }
    private var shown: [Account] { chosen.map { [$0] } ?? chat.accounts }
    private var lines: [Line] { chat.lines.filter { line in shown.contains { $0.id == line.account } }.sorted { $0.at > $1.at } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "bubble.left.and.bubble.right.fill").foregroundStyle(ink.level(.calm)).font(.system(size: 11))
                Text("Google Chat").font(.system(size: 12.5, weight: .semibold)).fixedSize()
                if chat.accounts.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            tab("All", unread: nil, isOn: chosen == nil) { choice = "" }
                            ForEach(chat.accounts) { account in tab(account.name, unread: account.unread, isOn: account.id == chosen?.id) { choice = account.id.uuidString } }
                        }
                    }
                    .scrollIndicators(.never).padding(.leading, 6)
                }
                Spacer(minLength: 0)
                if let account = chosen ?? chat.accounts.first {
                    Button { chat.onBrowser(account.id) } label: {
                        Image(systemName: "arrow.up.right.square").font(.system(size: 12)).foregroundStyle(ink.agent(.geminiApp)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).tip("Open Google Chat in the browser").accessibilityLabel("Open Google Chat in the browser")
                }
            }
            ForEach(shown.filter { $0.state != .ready }) { problem($0) }
            ForEach(lines.prefix(3)) { row($0) }
            if lines.isEmpty { quiet }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard()
    }

    @ViewBuilder private var quiet: some View {
        ForEach(shown.filter { $0.state == .ready }) { account in
            Button { chat.onOpen(account.id, nil) } label: {
                HStack {
                    Text(chat.accounts.count > 1 ? "\(account.name): \(words(account.unread))" : words(account.unread)).foregroundStyle(ink.secondary)
                    Spacer()
                    Text("Open").foregroundStyle(ink.agent(.geminiApp))
                }
                .font(.system(size: 11.5)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func words(_ unread: Int?) -> String {
        switch unread {
        case nil: "unread number unavailable"
        case 0?: "nothing new"
        case let count?: "\(count) unread"
        }
    }

    private func problem(_ account: Account) -> some View {
        Text(account.state == .loading ? "\(account.name): loading\u{2026}" : "\(account.name): unavailable")
            .font(.system(size: 11.5)).foregroundStyle(ink.secondary)
    }

    private func tab(_ title: String, unread: Int?, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title).lineLimit(1)
                if let unread, unread > 0 {
                    Text("\(unread)").font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(.black)
                        .padding(.horizontal, 5).background(ink.level(.calm), in: Capsule())
                }
            }
            .font(.system(size: 11.5, weight: isOn ? .semibold : .regular))
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(.white.opacity(isOn ? 0.2 : 0.06), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func row(_ line: Line) -> some View {
        Button { chat.onOpen(line.account, line.id) } label: {
            HStack(spacing: 9) {
                Text(line.title.first.map { String($0).uppercased() } ?? "?").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 24, height: 24).background(ink.level(.warm), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        Text(line.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(Format.clock(line.at, now: now)).font(.system(size: 10.5)).monospacedDigit().foregroundStyle(ink.secondary)
                    }
                    HStack {
                        Text(line.text).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(chat.accounts.first { $0.id == line.account }?.name ?? "").lineLimit(1)
                    }
                    .font(.system(size: 11)).foregroundStyle(ink.secondary)
                }
            }
            .padding(7).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// One account's chats on Google's own page, inside the panel.
struct ChatPageView: View {
    let name: String
    let page: WKWebView
    let notch: CGSize
    let onBack: () -> Void
    let onBrowser: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            // Beside the notch, so that no line is lost to it.
            HStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button(action: onBack) { Label("Back", systemImage: "chevron.left").contentShape(Rectangle()) }.buttonStyle(.plain).fixedSize()
                    Text(name).fontWeight(.semibold).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                Color.clear.frame(width: notch.width)
                Button("Open in browser", action: onBrowser).buttonStyle(.plain).foregroundStyle(NotchOverview.ink.agent(.geminiApp))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 6)
            .frame(height: max(notch.height, 32))
            WebPage(page: page).frame(height: 380).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private struct WebPage: NSViewRepresentable {
        let page: WKWebView
        func makeNSView(context: Context) -> NSView { NSView() }
        func updateNSView(_ view: NSView, context: Context) {
            guard page.superview !== view else { return }
            view.subviews.forEach { $0.removeFromSuperview() }
            page.pageZoom = 0.8
            page.frame = view.bounds
            page.autoresizingMask = [.width, .height]
            view.addSubview(page)
        }
    }
}
