import Foundation

/// Position maths in AppKit coordinates (origin at the bottom left).
enum EdgeSnapper {
    static func edge(mode: EdgeMode, centerX: CGFloat, screen: CGRect) -> Edge {
        switch mode {
        case .left: .left
        case .right: .right
        case .both: centerX < screen.midX ? .left : .right
        case .top: .top
        }
    }

    static func fraction(edge: Edge, frame: CGRect, screen: CGRect) -> Double {
        let span = span(edge)
        let place = edge == .top
            ? (frame.midX - span / 2 - screen.minX) / (screen.width - span)
            : (screen.maxY - frame.maxY) / (screen.height - span)
        return min(max(place, 0), 1)
    }

    static func frame(edge: Edge, y: Double, size: CGSize, screen: CGRect) -> CGRect {
        let span = span(edge)
        if edge == .top {
            let center = screen.minX + span / 2 + y * (screen.width - span)
            let x = min(max(center - size.width / 2, screen.minX), screen.maxX - size.width)
            return CGRect(origin: CGPoint(x: x, y: screen.maxY - size.height), size: size)
        }
        let top = screen.maxY - y * (screen.height - span)
        return CGRect(
            x: edge == .left ? screen.minX : screen.maxX - size.width,
            y: max(top - size.height, screen.minY),
            width: size.width, height: size.height)
    }

    /// Length kept clear along the edge. On the top edge it fits the hover title, so that never has to shift.
    private static func span(_ edge: Edge) -> CGFloat {
        edge == .top ? Layout.peek(.top).width : Layout.folded(edge).height
    }
}
