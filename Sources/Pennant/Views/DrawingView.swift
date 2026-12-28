import SwiftUI

/// The ink on a note, and the surface it is drawn on.
struct DrawingView: View {
    let strokes: [[CGPoint]]
    let isActive: Bool
    let height: CGFloat
    let onDraw: (_ point: CGPoint, _ isNewStroke: Bool) -> Void

    var body: some View {
        Path { path in
            for stroke in strokes where !stroke.isEmpty {
                path.addLines(stroke + [stroke[stroke.count - 1]])  // the repeat makes a single tap a dot
            }
        }
        .stroke(Color(nsColor: Theme.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        .frame(width: Layout.openWidth, height: height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { onDraw($0.location, $0.translation == .zero) })
        .allowsHitTesting(isActive)
        .accessibilityHidden(true)
    }
}
