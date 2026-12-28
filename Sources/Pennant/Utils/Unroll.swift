import Foundation

/// How a banner hangs at one moment: the title bar slides out carrying the rolled cloth, the roll
/// drops and unwinds, then the cloth gives a small tug as it lands. Folding is the same, backwards.
struct Unroll {
    let slide: Double  // the title bar: 0 is the folded strip, 1 is full width
    let length: CGFloat  // cloth hanging flat above the middle of the roll
    let radius: CGFloat  // the roll, thinner as cloth leaves it
    let tug: Double  // 1 at the height of the pull when the cloth runs out

    /// `progress` runs evenly from 0 (folded) to 1 (open).
    init(_ progress: Double, height: CGFloat = Layout.bodyHeight) {
        let landing = 0.82
        let s = min(max(progress / 0.25, 0), 1)
        slide = s * s * (3 - 2 * s)
        let fall = min(max((progress - 0.2) / (landing - 0.2), 0), 1)
        let dropped = pow(fall, 1.6)  // speeds up as it falls
        radius = Layout.rollRadius * slide * (1 - dropped).squareRoot()
        length = radius + (height - radius) * dropped
        tug = progress > landing ? sin((progress - landing) / (1 - landing) * .pi) : 0
    }
}
