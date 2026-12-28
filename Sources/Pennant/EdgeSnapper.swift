import Foundation

/// Position maths in AppKit coordinates (origin at the bottom left).
enum EdgeSnapper {
    static func edge(mode: EdgeMode, centerX: CGFloat, screen: CGRect) -> Edge {
        switch mode {
        case .left: .left
        case .right: .right
        case .both: centerX < screen.midX ? .left : .right
        }
    }

    static func fraction(top: CGFloat, screen: CGRect, foldedHeight: CGFloat) -> Double {
        min(max((screen.maxY - top) / (screen.height - foldedHeight), 0), 1)
    }

    static func frame(edge: Edge, y: Double, size: CGSize, screen: CGRect, foldedHeight: CGFloat) -> CGRect {
        let top = screen.maxY - y * (screen.height - foldedHeight)
        return CGRect(
            x: edge == .left ? screen.minX : screen.maxX - size.width,
            y: max(top - size.height, screen.minY),
            width: size.width, height: size.height)
    }
}
