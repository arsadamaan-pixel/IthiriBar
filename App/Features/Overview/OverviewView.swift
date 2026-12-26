import SwiftUI
import IthiriBarKit

/// The panel in the chosen style. The popover and the Dock window both draw this; the
/// style decides everything below it.
struct OverviewView: View {
    let style: PanelStyleID
    let context: OverviewContext

    var body: some View {
        PanelStyles.style(style).overview(context)
            // One tip layer per panel, at its root: the cards are drawn over everything
            // and placed inside the panel's own frame.
            .tipLayer()
    }
}




