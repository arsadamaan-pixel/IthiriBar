import SwiftUI
import IthiriBarKit

/// The default panel: a ring per provider, the sessions running now, then every limit.
enum OrbitStyle: PanelStyle {
    static let id = PanelStyleID.orbit
    static let title = "Orbit"
    static let summary = "A ring per provider, live sessions with their tokens, then every limit."
    static let width: CGFloat = 384

    static func overview(_ context: OverviewContext) -> AnyView {
        AnyView(OrbitOverview(context: context, style: id))
    }

    /// Whether the logo and the Live line move. Theirs is a setting of its own because they
    /// run with Reduce Motion too; everything else in the panel follows that.
    static let animatesKey = "orbitAnimates"
}

/// The same switch for every style: they share the header and the footer.
struct AnimationSettings: View {
    @AppStorage(OrbitStyle.animatesKey) private var animates = true

    var body: some View {
        Section {
            Toggle("Animate the logo, the Live line and the figures beside the notch", isOn: $animates)
        } footer: {
            Footnote("When off, both stand still. The sessions update just the same.")
        }
    }
}

/// The panel's colours, per appearance. Text keeps 4.5:1 or more on its ground.
struct OrbitInk {
    let scheme: ColorScheme
    /// Tiles and Timeline in light mode look like an LCD screen: one dark ink on grey-green.
    var isLCD = false
    let ground: Color
    let card: Color
    let line: Color
    let track: Color
    let primary: Color
    let secondary: Color

    func agent(_ agent: Agent) -> Color { isLCD ? primary : Palette.agent(agent, scheme) }

    func level(_ level: Palette.Level) -> Color {
        guard isLCD else { return Palette.color(level, scheme) }
        return level == .hot ? Self.lcdRed : primary
    }

    /// A figure's colour: the text's own until its window is filling up.
    func figure(_ percent: Double) -> Color {
        let level = Palette.level(percent)
        return level == .calm ? primary : self.level(level)
    }

    static func ink(_ scheme: ColorScheme, _ style: PanelStyleID) -> OrbitInk {
        if scheme == .dark {
            OrbitInk(scheme: scheme, ground: Color(red: 0.035, green: 0.047, blue: 0.075), card: .white.opacity(0.055),
                     line: .white.opacity(0.09), track: .white.opacity(0.13),
                     primary: .white.opacity(0.96), secondary: .white.opacity(0.64))
        } else if style == .orbit {
            OrbitInk(scheme: scheme, ground: Color(red: 0.957, green: 0.965, blue: 0.980), card: .white,
                     line: .black.opacity(0.08), track: .black.opacity(0.11),
                     primary: .black.opacity(0.90), secondary: .black.opacity(0.62))
        } else {
            OrbitInk(scheme: scheme, isLCD: true, ground: Color(red: 0.765, green: 0.812, blue: 0.682), card: lcdInk.opacity(0.10),
                     line: lcdInk.opacity(0.45), track: lcdInk.opacity(0.14),
                     primary: lcdInk, secondary: lcdInk.opacity(0.82))
        }
    }

    private static let lcdInk = Color(red: 0.090, green: 0.141, blue: 0.082)  // #172415
    private static let lcdRed = Color(red: 0.561, green: 0.086, blue: 0.051)  // #8F160D
}
