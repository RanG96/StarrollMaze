import Foundation

@main struct MazeTests {
    static func main() {
        // Missing a passage or carving through an outside edge breaks these invariants.
        for columns in [5, 6, 7, 9, 10, 11, 13, 16] {
            for seed in 1...40 {
                let maze = Maze(columns: columns, rows: columns + 2, seed: UInt64(seed))
                let flipped = maze.transposed()
                precondition(flipped.columns == maze.rows && flipped.rows == maze.columns)
                precondition(flipped.transposed().cells == maze.cells, "Rotating layout must preserve the maze")
                for original in maze.cells.indices {
                    let mapped = (original % maze.columns) * maze.rows + original / maze.columns
                    let expected = Set(maze.neighbors(of: original).map { ($0 % maze.columns) * maze.rows + $0 / maze.columns })
                    precondition(Set(flipped.neighbors(of: mapped)) == expected, "Landscape layout must preserve every passage")
                }
                let count = maze.columns * maze.rows
                var visited: Set<Int> = [0]
                var queue = [0]
                var passages = 0
                while !queue.isEmpty {
                    let cell = queue.removeFirst()
                    for neighbor in maze.neighbors(of: cell) {
                        precondition(maze.neighbors(of: neighbor).contains(cell), "Passages must be reciprocal")
                        passages += 1
                        if visited.insert(neighbor).inserted { queue.append(neighbor) }
                    }
                }
                precondition(visited.count == count, "Every cell must be reachable")
                precondition(passages / 2 == count - 1, "Maze must have one unambiguous route")
                for row in 0..<maze.rows {
                    precondition(maze.hasWall(row * columns, .west))
                    precondition(maze.hasWall(row * columns + columns - 1, .east))
                }
                for col in 0..<columns {
                    precondition(maze.hasWall(col, .north))
                    precondition(maze.hasWall((maze.rows - 1) * columns + col, .south))
                }
                let path = maze.path(from: 0, to: count - 1)
                precondition(path.first == 0 && path.last == count - 1, "Hint must reach the goal")
                for pair in zip(path, path.dropFirst()) {
                    precondition(maze.neighbors(of: pair.0).contains(pair.1), "Hint cannot cross walls")
                }
            }
        }
        let first = Maze(columns: 7, rows: 9, seed: 42)
        precondition(first.cells == Maze(columns: 7, rows: 9, seed: 42).cells, "Levels must be repeatable")
        precondition(first.cells != Maze(columns: 7, rows: 9, seed: 43).cells, "Different levels need different layouts")
        print("PASS: 320 mazes — connectivity, reciprocal walls, closed boundaries, valid hints, deterministic generation")
    }
}
