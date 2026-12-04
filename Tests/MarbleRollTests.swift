import Foundation
import simd
@main struct MarbleRollTests {
    static func main() {
        var roll = MarbleRoll()
        roll.move(dx: 0, dy: 0, radius: 10)
        precondition(simd_length(roll.orientation - SIMD4(0, 0, 0, 1)) < 1e-10)
        roll.move(dx: 5, dy: 0, radius: 10)
        let first = roll.orientation
        precondition(abs(first.y - sin(0.25)) < 1e-10 && abs(first.w - cos(0.25)) < 1e-10)
        roll.move(dx: -5, dy: 0, radius: 10)
        precondition(simd_length(roll.orientation - SIMD4(0, 0, 0, 1)) < 1e-10)
        var vertical = MarbleRoll()
        vertical.move(dx: 0, dy: 5, radius: 10)
        precondition(vertical.orientation.x < 0 && abs(vertical.orientation.y) < 1e-10)
        var small = MarbleRoll(), large = MarbleRoll()
        small.move(dx: 4, dy: 3, radius: 10); large.move(dx: 8, dy: 6, radius: 20)
        precondition(simd_length(small.orientation-large.orientation) < 1e-10)
        for _ in 0..<10000 { small.move(dx: 0.3, dy: -0.2, radius: 10) }
        precondition(abs(simd_length(small.orientation)-1) < 1e-10)
        let before = small.orientation
        small.transpose(); small.transpose()
        precondition(simd_length(before-small.orientation) < 1e-10)
        small.move(dx: .nan, dy: 0, radius: 10)
        precondition(small.orientation == before)
        print("PASS: rolling distance/radius, directional axes, reversal, scale independence, normalized orientation and rotation preservation")
    }
}
