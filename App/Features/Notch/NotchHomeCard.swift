import SwiftUI
import IthiriBarKit

/// Whether the user's smart home is connected and works; a click opens its own page.
struct HomeCard: View {
    struct Content {
        /// Off: no address has been entered yet.
        let reach: HomeModel.Reach
        let status: HomeStatus?
        var onOpen: () -> Void = {}
        var onSetUp: () -> Void = {}
    }

    let home: Content
    let now: Date
    let ink: OrbitInk

    var body: some View {
        if home.reach == .off {
            HStack(spacing: 6) {
                title
                Spacer()
                Text("not set up").font(.system(size: 11.5)).foregroundStyle(ink.secondary)
                Button("Add\u{2026}", action: home.onSetUp).controlSize(.small).accessibilityLabel("Add your smart home's address")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .notchCard()
        } else {
            Button(action: home.onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        title
                        Spacer()
                        Label(connection, systemImage: symbol).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tone)
                        Image(systemName: "arrow.up.right.square").font(.system(size: 12)).foregroundStyle(ink.agent(.geminiApp))
                    }
                    ForEach(explanation, id: \.self) {
                        Text($0).font(.system(size: 11.5)).foregroundStyle(ink.secondary).lineLimit(3).multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .notchCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Smart home, \(connection)")
            .accessibilityValue(explanation.joined(separator: ". "))
            .accessibilityHint("Opens your smart home's page")
        }
    }

    private var title: some View {
        HStack(spacing: 6) {
            Image(systemName: "house.fill").foregroundStyle(tone).font(.system(size: 12))
            Text("Smart home").font(.system(size: 12.5, weight: .semibold)).fixedSize()
        }
    }

    private var tone: Color {
        switch home.reach {
        case .off, .reading: ink.secondary
        case .notReached: ink.level(.hot)
        case .reached:
            switch home.status?.state {
            case .down: ink.level(.hot)
            case .unknown: ink.level(.warm)
            case .working, nil: ink.level(.calm)
            }
        }
    }

    private var connection: String {
        switch home.reach {
        case .off, .reading: "Checking\u{2026}"
        case .notReached: "Not connected"
        case .reached: home.status?.state == .down ? "Not working" : "Connected"
        }
    }

    private var symbol: String {
        switch home.reach {
        case .off, .reading: "ellipsis"
        case .notReached: "wifi.slash"
        case .reached: home.status?.state == .down ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
        }
    }

    /// The server's own words.
    private var explanation: [String] {
        guard home.reach == .reached else { return home.reach == .notReached ? ["No answer from its address."] : [] }
        guard let status = home.status else { return [] }
        var lines = [status.cause].compactMap { $0 }
        if status.state == .unknown { lines.insert("It does not say whether the home works.", at: 0) }
        if status.state == .down {
            if let since = status.outageSince { lines.append("Since \(Format.clock(since, now: now))") }
            lines += [status.action].compactMap { $0 }
        }
        return lines
    }
}
