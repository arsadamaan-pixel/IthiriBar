import CoreGraphics

/// Where the notch is, and where a panel that hangs from it goes. Screen coordinates, with
/// the origin at the bottom left as AppKit has it.
public enum NotchGeometry {
    /// Whether one of the windows takes the display's whole height, which the menu bar prevents
    /// otherwise. In Split View two of them share its width.
    public static func isFullScreen(screen: CGRect, windows: [CGRect]) -> Bool {
        windows.contains { $0.minX >= screen.minX && $0.maxX <= screen.maxX && $0.maxY == screen.maxY && $0.height == screen.height }
    }

    /// The clear sign in full screen, where a drawn notch would be: at the very edge, and so low
    /// that the names of a browser's tabs stay free below it.
    public static func glassSign(notch: CGRect) -> CGRect {
        CGRect(x: (notch.midX - 62).rounded(), y: notch.maxY - 16, width: 124, height: 16)
    }

    /// Only the logo accepts clicks while the sign lies over full-screen content.
    public static func glassLogo(notch: CGRect) -> CGRect {
        let sign = glassSign(notch: notch)
        return CGRect(x: sign.minX, y: sign.minY, width: 20, height: sign.height)
    }

    /// The notch between the two parts of the menu bar beside it; nil on a display without one.
    public static func notch(screen: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?) -> CGRect? {
        guard safeTop > 0, let left, let right, right.minX > left.maxX else { return nil }
        return CGRect(x: left.maxX, y: screen.maxY - safeTop, width: right.minX - left.maxX, height: safeTop)
    }

    /// Where a notch is drawn on a display without one: in the middle of the menu bar and as
    /// high as that, or of a usual height while the menu bar is hidden.
    public static func drawnNotch(screen: CGRect, visible: CGRect) -> CGRect {
        let bar = screen.maxY - visible.maxY, height = bar > 0 ? bar : 30
        return CGRect(x: (screen.midX - 185 / 2).rounded(), y: screen.maxY - height, width: 185, height: height)
    }

    /// A panel of `size` hanging from the top edge, centred on the notch. It is made smaller
    /// where the display is, and moved where it would stand out over the side.
    public static func frame(size: CGSize, notch: CGRect, screen: CGRect, margin: CGFloat = 8) -> CGRect {
        let width = min(size.width, screen.width - 2 * margin), height = min(size.height, screen.height - margin)
        let x = min(max(notch.midX - width / 2, screen.minX + margin), screen.maxX - margin - width)
        return CGRect(x: x, y: screen.maxY - height, width: width, height: height)
    }
}
