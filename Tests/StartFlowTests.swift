import Foundation

@main struct StartFlowTests {
    static func main() {
        var flow = GameStartFlow()
        precondition(flow.inMenu && !flow.isPlaying)
        flow.begin()
        precondition(!flow.inMenu && flow.countdown == 3 && !flow.isPlaying)
        for expected in [2, 1, 0] {
            flow.advance()
            precondition(flow.countdown == expected && !flow.isPlaying)
        }
        flow.advance()
        precondition(flow.countdown == nil && flow.isPlaying)
        flow.begin()
        precondition(flow.countdown == 3 && !flow.isPlaying)
        flow.returnToMenu()
        flow.advance()
        precondition(flow.inMenu && flow.countdown == nil && !flow.isPlaying)
        print("Start flow checks passed")
    }
}
