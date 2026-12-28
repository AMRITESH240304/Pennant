import Foundation
import Testing
@testable import Pennant

@MainActor
struct EdgeSnapperTests {
    private let screen = CGRect(x: 100, y: 50, width: 1000, height: 800)

    @Test func picksTheEdgeTheSettingAllows() {
        #expect(EdgeSnapper.edge(mode: .left, centerX: 1000, screen: screen) == .left)
        #expect(EdgeSnapper.edge(mode: .right, centerX: 110, screen: screen) == .right)
        #expect(EdgeSnapper.edge(mode: .both, centerX: 590, screen: screen) == .left)
        #expect(EdgeSnapper.edge(mode: .both, centerX: 610, screen: screen) == .right)
        #expect(EdgeSnapper.edge(mode: .top, centerX: 110, screen: screen) == .top)
    }

    @Test(arguments: [Edge.left, .right, .top])
    func staysOnScreenAndRemembersItsPlace(edge: Edge) {
        for y in [0, 0.3, 1] {
            let frames = [Layout.folded(edge), Layout.peek(edge), Layout.open(edge)].map {
                EdgeSnapper.frame(edge: edge, y: y, size: $0, screen: screen)
            }
            #expect(frames.allSatisfy(screen.contains))
            #expect(abs(EdgeSnapper.fraction(edge: edge, frame: frames[0], screen: screen) - y) < 0.0001)
            if edge == .top { #expect(frames.allSatisfy { $0.maxY == 850 } && frames[0].midX == frames[1].midX) }
            if edge == .left { #expect(frames.allSatisfy { $0.minX == 100 }) }
            if edge == .right { #expect(frames.allSatisfy { $0.maxX == 1100 }) }
        }
        let outside = CGRect(x: 5000, y: -5000, width: 20, height: 20)
        #expect(EdgeSnapper.fraction(edge: edge, frame: outside, screen: screen) == 1)
    }
}
