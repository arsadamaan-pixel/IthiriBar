import AppKit
import SwiftUI
import IthiriBarKit

/// The design's colours. Two sets, one per appearance: the level colours are brighter on the
/// dark page.
enum Palette {
    // MARK: Level colours (thresholds 60 / 85)

    enum Level { case calm, warm, hot }

    static func level(_ percent: Double) -> Level {
        switch percent {
        case ..<60: .calm
        case ..<85: .warm
        default: .hot
        }
    }

    static func color(_ level: Level, _ scheme: ColorScheme) -> Color {
        Color(nsColor: nsColor(level, dark: scheme == .dark))
    }

    static func nsColor(_ level: Level, dark: Bool) -> NSColor {
        switch (level, dark) {
        case (.calm, true): NSColor(srgbRed: 0.231, green: 0.761, blue: 0.541, alpha: 1)   // #3BC28A
        case (.calm, false): NSColor(srgbRed: 0.102, green: 0.459, blue: 0.322, alpha: 1)  // #1A7552
        case (.warm, true): NSColor(srgbRed: 0.867, green: 0.627, blue: 0.227, alpha: 1)   // #DDA03A
        case (.warm, false): NSColor(srgbRed: 0.541, green: 0.384, blue: 0.071, alpha: 1)  // #8A6212
        case (.hot, true): NSColor(srgbRed: 0.851, green: 0.361, blue: 0.322, alpha: 1)    // #D95C52
        case (.hot, false): NSColor(srgbRed: 0.753, green: 0.224, blue: 0.184, alpha: 1)   // #C0392F
        }
    }

    /// A status level in the same three colours the meters use. A dot and a full meter
    /// must never disagree about what red means, so this maps onto `Level` rather than
    /// bringing colours of its own: working is calm, degraded is warm, anything worse is
    /// hot, and a level nobody can read is grey.
    static func level(_ status: StatusLevel) -> Level? {
        switch status {
        case .operational: .calm
        case .degraded, .maintenance: .warm
        case .partial, .outage: .hot
        case .unknown: nil
        }
    }

    static func color(_ status: StatusLevel, _ scheme: ColorScheme) -> Color {
        guard let level = level(status) else { return glass(scheme).tertiary }
        return color(level, scheme)
    }

    // MARK: Agent colours

    static func agent(_ agent: Agent, _ scheme: ColorScheme) -> Color {
        switch (agent, scheme) {
        case (.claude, .dark): Color(red: 0.878, green: 0.541, blue: 0.376)   // #E08A60
        case (.claude, _): Color(red: 0.690, green: 0.333, blue: 0.173)       // #B0552C
        case (.codex, .dark): Color(red: 0.533, green: 0.580, blue: 0.910)    // #8894E8
        case (.codex, _): Color(red: 0.290, green: 0.349, blue: 0.722)        // #4A59B8
        case (.geminiApp, .dark): Color(red: 0.353, green: 0.690, blue: 1.0)      // #5AB0FF
        case (.geminiApp, _): Color(red: 0.063, green: 0.365, blue: 0.706)        // #105DB4
        case (.antigravity, .dark): Color(red: 0.290, green: 0.835, blue: 0.773)  // #4AD5C5
        case (.antigravity, _): Color(red: 0.0, green: 0.420, blue: 0.380)        // #006B61
        }
    }

    /// The same for AppKit, on black.
    static func nsColor(_ agent: Agent) -> NSColor { NSColor(Self.agent(agent, .dark)) }

    // MARK: Status page tokens

    /// What the status page is made of, per appearance.
    struct Glass {
        let hairline: Color
        let groupFill: Color
        let primary: Color
        let secondary: Color
        let tertiary: Color

        /// Dark: the system's own semantic colours, as a dark window and its grouped form
        /// use them.
        static let dark = Glass(
            // Separators at their faintest: `separatorColor` reads as bright lines on a dark panel.
            hairline: Color(nsColor: .quinaryLabel),
            groupFill: Color(nsColor: .tertiarySystemFill),
            primary: Color(nsColor: .labelColor),
            secondary: Color(nsColor: .secondaryLabelColor),
            tertiary: Color(nsColor: .tertiaryLabelColor)
        )

        static let light = Glass(
            hairline: .black.opacity(0.08),
            groupFill: .white.opacity(0.7),
            primary: .black.opacity(0.9),
            secondary: .black.opacity(0.64),
            tertiary: .black.opacity(0.52)
        )
    }

    static func glass(_ scheme: ColorScheme) -> Glass {
        scheme == .dark ? .dark : .light
    }
}
