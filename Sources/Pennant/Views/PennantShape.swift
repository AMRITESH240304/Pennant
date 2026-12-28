import SwiftUI

/// The banner's body: straight where it touches a screen edge, rounded where a free side meets the point.
struct PennantShape: Shape {
    let edge: Edge

    func path(in r: CGRect) -> Path {
        let shoulder = r.maxY - Layout.tip
        let point = CGPoint(x: r.midX, y: r.maxY)
        return Path { p in
            p.move(to: r.origin)
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addArc(
                tangent1End: CGPoint(x: r.maxX, y: shoulder), tangent2End: point,
                radius: edge == .right ? 0 : Layout.openCorner)
            p.addLine(to: point)
            p.addArc(
                tangent1End: CGPoint(x: r.minX, y: shoulder), tangent2End: r.origin,
                radius: edge == .left ? 0 : Layout.openCorner)
            p.closeSubpath()
        }
    }
}
