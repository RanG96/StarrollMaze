import Foundation

@main struct IterationTests {
    static func main() {
        precondition(MazeLevel.all.count == 12, "Need twelve progressive levels")
        precondition(MazeLevel.all.last!.columns >= 13 && MazeLevel.all.last!.rows >= 19, "Later levels need longer, more complex mazes")
        let final = MazeLevel.all.last!.maze
        let route = final.path(from: 0, to: final.cells.count - 1)
        precondition(route.count >= 2 * (final.columns + final.rows - 1))
        precondition(route.filter { final.neighbors(of: $0).count >= 3 }.count >= 12, "Final route needs real decisions")
        for level in MazeLevel.all {
            let maze = level.maze
            precondition(maze.path(from: 0, to: maze.cells.count - 1).count > 1)
        }
        for difficulty in RandomDifficulty.allCases {
            let first = MazeLevel.random(difficulty: difficulty, seed: 100)
            let same = MazeLevel.random(difficulty: difficulty, seed: 100)
            let other = MazeLevel.random(difficulty: difficulty, seed: 101)
            precondition(first.maze.cells == same.maze.cells, "A random map must be replayable")
            precondition(first.scoreKey != other.scoreKey, "Random-map records cannot mix")
            precondition(first.maze.cells != other.maze.cells, "New seeds must produce new maps")
            precondition(first.isRandom)
        }
        let animalMap = MazeLevel.random(difficulty: .medium, seed: 42, theme: .animals)
        let oceanMap = MazeLevel.random(difficulty: .medium, seed: 42, theme: .ocean)
        precondition(animalMap.scoreKey != oceanMap.scoreKey, "Different theme mechanisms must not share records")
        let defaults = UserDefaults(suiteName: "BalanceMaze.IterationTests")!
        defaults.removePersistentDomain(forName: "BalanceMaze.IterationTests")
        precondition(GameSettings.sensitivity(in: defaults) == 1.6)
        precondition(GameSettings.musicEnabled(in: defaults))
        defaults.set(1.0, forKey: "sensitivity")
        precondition(GameSettings.sensitivity(in: defaults) == 1.6, "Migrate the old sensitivity scale once")
        defaults.set(true, forKey: "sensitivity.v2")
        defaults.set(2.5, forKey: "sensitivity")
        precondition(GameSettings.sensitivity(in: defaults) == 2.5)
        defaults.set(9.0, forKey: "sensitivity")
        precondition(GameSettings.sensitivity(in: defaults) == 2.5, "Clamp invalid stored values")
        defaults.set(false, forKey: "music")
        precondition(!GameSettings.musicEnabled(in: defaults), "Remember music opt-out")
        defaults.removePersistentDomain(forName: "BalanceMaze.IterationTests")
        print("PASS: progressive levels, reproducible random maps, isolated records, preference migration and music defaults")
    }
}
