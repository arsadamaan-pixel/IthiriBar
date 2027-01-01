import SwiftUI
import IthiriBarKit

/// Whether the user's smart home is connected and works; a click opens its own page.
struct HomeTile: View {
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
            NotchTile(title: "Smart home", symbol: "house.fill", note: "", noteColor: ink.secondary, ink: ink) {
                HStack {
                    Text("Not set up").foregroundStyle(ink.secondary)
                    Spacer(minLength: 4)
                    NotchPill(title: "Add\u{2026}", ink: ink, action: home.onSetUp).accessibilityLabel("Add your smart home's address")
                }
            }
        } else {
            Button(action: home.onOpen) {
                NotchTile(title: "Smart home", symbol: "house.fill", note: "", noteColor: ink.secondary, ink: ink) {
                    HStack(spacing: 5) {
                        Image(systemName: symbol)
                        Text(connection).fontWeight(.semibold).lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.up.right.square").foregroundStyle(ink.agent(.geminiApp))
                    }
                    .foregroundStyle(tone)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .tip(connection, (explanation + ["Click to open its page."]).joined(separator: " "))
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Smart home, \(connection)")
            .accessibilityValue(explanation.joined(separator: ". "))
            .accessibilityHint("Opens your smart home's page")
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
