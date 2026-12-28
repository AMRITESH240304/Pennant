import Foundation
import Testing
@testable import Pennant

struct UnrollTests {
    @Test func startsRolledUpAndEndsFlat() {
        let folded = Unroll(0), open = Unroll(1)
        #expect(folded.slide == 0 && folded.length == 0 && folded.radius == 0)
        #expect(open.slide == 1 && open.length == Layout.bodyHeight && open.radius == 0)
        #expect(open.tug < 0.0001)
    }

    @Test func onlyEverUnwindsDownwards() {
        let steps = stride(from: 0.25, through: 1, by: 0.01).map { Unroll($0) }
        for (a, b) in zip(steps, steps.dropFirst()) {
            #expect(b.length >= a.length && b.radius <= a.radius && b.length <= Layout.bodyHeight)
        }
    }
}
