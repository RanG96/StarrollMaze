import Foundation
@main struct BranchingTests {
    static func main() {
        func metrics(_ maze: Maze) -> (Int, Int) {
            let route = maze.path(from: 0, to: maze.cells.count-1)
            return (maze.cells.indices.filter { maze.neighbors(of: $0).count >= 3 }.count,
                    route.filter { maze.neighbors(of: $0).count >= 3 }.count)
        }
        var oldJunctions = 0, newJunctions = 0, oldChoices = 0, newChoices = 0
        for seed in 1...32 {
            let old = metrics(Maze(columns: 10, rows: 16, seed: UInt64(seed)))
            let maze = Maze(columns: 10, rows: 16, seed: UInt64(seed), branching: true)
            let new = metrics(maze)
            oldJunctions += old.0; newJunctions += new.0
            oldChoices += old.1; newChoices += new.1
            precondition(maze.cells == Maze(columns: 10, rows: 16, seed: UInt64(seed), branching: true).cells)
            // A perfect maze remains fully reachable with exactly V-1 passages.
            var seen: Set<Int> = [0], queue = [0], head = 0, edges = 0
            while head < queue.count {
                let current = queue[head]; head += 1
                for next in maze.neighbors(of: current) {
                    edges += 1
                    precondition(maze.neighbors(of: next).contains(current))
                    if seen.insert(next).inserted { queue.append(next) }
                }
            }
            precondition(seen.count == maze.cells.count && edges/2 == maze.cells.count-1)
            precondition(maze.transposed().transposed().cells == maze.cells)
        }
        precondition(newJunctions > oldJunctions*13/10, "Advanced maps need materially more forks")
        precondition(newChoices > oldChoices*15/10, "Forks must appear on the actual solution route")
        print("PASS: 32 branched maps — connectivity, uniqueness, transpose, forks \(oldJunctions)→\(newJunctions), route choices \(oldChoices)→\(newChoices)")
    }
}
