import SwiftUI

/// The app's own mark: a ring with a part still open, and a dot where the open part ends.
/// "Ithiri" is what is left.
struct MarkView: View {
    var size: CGFloat = 16

    var body: some View {
        let line = size * 0.15
        ZStack {
            Circle().trim(from: 0, to: 0.68)
                .stroke(style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Circle().frame(width: line * 1.5, height: line * 1.5)
                .offset(y: -(size - line) / 2)
                .rotationEffect(.degrees(-58))
            Circle().frame(width: size * 0.22, height: size * 0.22)
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
