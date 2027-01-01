import CoreGraphics

/// Where the notch is, and where a panel that hangs from it goes. Screen coordinates, with
/// the origin at the bottom left as AppKit has it.
public enum NotchGeometry {
    /// Whether a window reaches higher than an ordinary one may, and it or one just as wide below it
    /// reaches the bottom: Chromium browsers put their tabs, their toolbar and the page in windows of their own.
    /// Without a notch the top is the display's edge. Beside a real notch macOS keeps the top black and the
    /// window ends below it, one point above `ordinaryTop`. In Split View two apps share the width.
    /// shortcut: with a menu bar that always hides, `ordinaryTop` may be as high; measure there if it is ever used.
    public static func isFullScreen(screen: CGRect, ordinaryTop: CGFloat, windows: [CGRect]) -> Bool {
        let own = windows.filter { $0.minX >= screen.minX && $0.maxX <= screen.maxX }
        let bottoms = own.filter { $0.minY == screen.minY }
        return own.contains { top in
            (top.maxY == screen.maxY || top.maxY > ordinaryTop) && bottoms.contains { $0.minX == top.minX && $0.width == top.width }
        }
    }

    /// What takes a click in full screen, where no notch is drawn: only the very edge of its
    /// place, so that a browser's tabs below it stay free.
    public static func fullScreenEdge(notch: CGRect) -> CGRect {
        CGRect(x: notch.minX, y: notch.maxY - 6, width: notch.width, height: 6)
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
