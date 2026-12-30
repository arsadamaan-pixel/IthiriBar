import CoreGraphics

/// Where the notch is, and where a panel that hangs from it goes. Screen coordinates, with
/// the origin at the bottom left as AppKit has it.
public enum NotchGeometry {
    /// The notch between the two parts of the menu bar beside it; nil on a display without one.
    public static func notch(screen: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?) -> CGRect? {
        guard safeTop > 0, let left, let right, right.minX > left.maxX else { return nil }
        return CGRect(x: left.maxX, y: screen.maxY - safeTop, width: right.minX - left.maxX, height: safeTop)
    }

    /// A panel of `size` hanging from the top edge, centred on the notch. It is made smaller
    /// where the display is, and moved where it would stand out over the side.
    public static func frame(size: CGSize, notch: CGRect, screen: CGRect, margin: CGFloat = 8) -> CGRect {
        let width = min(size.width, screen.width - 2 * margin), height = min(size.height, screen.height - margin)
        let x = min(max(notch.midX - width / 2, screen.minX + margin), screen.maxX - margin - width)
        return CGRect(x: x, y: screen.maxY - height, width: width, height: height)
    }
}
