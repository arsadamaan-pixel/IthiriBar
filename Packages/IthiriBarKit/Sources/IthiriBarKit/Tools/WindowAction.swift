import Foundation

/// What can be done with the window in front, and where that puts it.
///
/// Every rectangle here has its origin at the top left with y growing downwards, as the
/// Accessibility interface of macOS has it.
public enum WindowAction: String, CaseIterable, Codable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case maximize, center, fullScreen, nextDisplay, minimizeOthers, restore

    public var title: String {
        switch self {
        case .leftHalf: "Left half"
        case .rightHalf: "Right half"
        case .topHalf: "Top half"
        case .bottomHalf: "Bottom half"
        case .topLeft: "Top left corner"
        case .topRight: "Top right corner"
        case .bottomLeft: "Bottom left corner"
        case .bottomRight: "Bottom right corner"
        case .maximize: "Maximize"
        case .center: "Center"
        case .fullScreen: "Full screen"
        case .nextDisplay: "Next display"
        case .minimizeOthers: "Minimize the others"
        case .restore: "Back to where it was"
        }
    }

    /// The place on a display whose free area is `visible`, for a window of `size`. Nil for the
    /// actions that are not a place on one display.
    public func frame(in visible: CGRect, size: CGSize, gap: CGFloat = 0) -> CGRect? {
        let area = visible.insetBy(dx: gap, dy: gap)
        let half = CGSize(width: (area.width - gap) / 2, height: (area.height - gap) / 2)
        let right = area.minX + half.width + gap, lower = area.minY + half.height + gap
        let frame: CGRect
        switch self {
        case .leftHalf: frame = CGRect(x: area.minX, y: area.minY, width: half.width, height: area.height)
        case .rightHalf: frame = CGRect(x: right, y: area.minY, width: half.width, height: area.height)
        case .topHalf: frame = CGRect(x: area.minX, y: area.minY, width: area.width, height: half.height)
        case .bottomHalf: frame = CGRect(x: area.minX, y: lower, width: area.width, height: half.height)
        case .topLeft: frame = CGRect(origin: area.origin, size: half)
        case .topRight: frame = CGRect(origin: CGPoint(x: right, y: area.minY), size: half)
        case .bottomLeft: frame = CGRect(origin: CGPoint(x: area.minX, y: lower), size: half)
        case .bottomRight: frame = CGRect(origin: CGPoint(x: right, y: lower), size: half)
        case .maximize: frame = area
        case .center:
            let fitted = CGSize(width: min(size.width, area.width), height: min(size.height, area.height))
            frame = CGRect(origin: CGPoint(x: area.midX - fitted.width / 2, y: area.midY - fitted.height / 2), size: fitted)
        case .fullScreen, .nextDisplay, .minimizeOthers, .restore: return nil
        }
        // Rounded by its edges, so that neighbours neither overlap nor leave a line between them.
        let x = frame.minX.rounded(), y = frame.minY.rounded()
        return CGRect(x: x, y: y, width: frame.maxX.rounded() - x, height: frame.maxY.rounded() - y)
    }

    /// The wheel's eight directions, clockwise from the right.
    public static let wheel: [WindowAction] = [.rightHalf, .bottomRight, .bottomHalf, .bottomLeft, .leftHalf, .topLeft, .topHalf, .topRight]

    /// The direction the pointer has gone from where it was, or nil while it is within `reach`.
    public static func pointed(from start: CGPoint, to pointer: CGPoint, reach: CGFloat) -> WindowAction? {
        let dx = pointer.x - start.x, dy = pointer.y - start.y
        guard hypot(dx, dy) > reach else { return nil }
        let eighth = Int((atan2(dy, dx) / (.pi / 4)).rounded())
        return wheel[(eighth + 8) % 8]
    }
}

public enum WindowPlace {
    /// The same place on another display: as far from its edges, in proportion, and no larger than it.
    public static func moved(_ frame: CGRect, from old: CGRect, to new: CGRect) -> CGRect {
        let size = CGSize(width: min(frame.width / old.width, 1) * new.width, height: min(frame.height / old.height, 1) * new.height)
        let x = new.minX + (frame.minX - old.minX) / old.width * new.width
        let y = new.minY + (frame.minY - old.minY) / old.height * new.height
        return CGRect(origin: inside(new, origin: CGPoint(x: x, y: y), size: size), size: size).integral
    }

    /// Where a window that turned out larger than asked must start to stay on its display.
    public static func inside(_ visible: CGRect, origin: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(x: max(visible.minX, min(origin.x, visible.maxX - size.width)), y: max(visible.minY, min(origin.y, visible.maxY - size.height)))
    }

    /// Between AppKit's rectangles (origin at the bottom left of the first display) and these.
    public static func flipped(_ rect: CGRect, firstDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: firstDisplayHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
