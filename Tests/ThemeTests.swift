import Foundation
@main struct ThemeTests {
    static func main() {
        precondition(Set(MazeLevel.all.map { $0.theme }).count == 6)
        precondition(Set(MazeTheme.allCases.map { $0.artAsset }).count == 6, "Themes must each have their own art")
        precondition(Set(MazeLevel.all.map { $0.artAsset }).count == 12, "Each fixed level needs its own illustration")
        precondition(Set(MazeTheme.allCases.map { $0.ballAsset }).count == 6, "Marbles need distinct theme sprites")
        precondition(MazeLevel.all[8].artAsset == "LevelClouds2", "Cloud steps should show the rainbow cloud path")
        precondition(MazeLevel.all[9].artAsset == "LevelSkyCastle", "Sky Castle needs its dedicated castle artwork")
        precondition(MazeLevel.all[9].artAsset != MazeTheme.clouds.artAsset)
        precondition(Set(MazeLevel.all.map(\.wallStyle)).count == 12, "Every fixed level needs a distinct wall construction")
        precondition(MazeLevel.all[2].wallStyle == .marshmallow)
        precondition(MazeLevel.all[3].wallStyle == .pudding)
        for theme in MazeTheme.allCases {
            let random = MazeLevel.random(difficulty: .medium, seed: 42, theme: theme)
            precondition(random.artAsset == MazeLevel.random(difficulty: .medium, seed: 42, theme: theme).artAsset)
            let autoThemeMaps = (0..<12).map { MazeLevel.random(difficulty: .medium, seed: UInt64($0)) }.filter { $0.theme == theme }
            precondition(Set(autoThemeMaps.map(\.artAsset)).count == 2, "Automatic theme selection must allow both illustrations")
        }
        for level in MazeLevel.all {
            let maze = level.maze
            let pieces = MazeFeatures(maze: maze, theme: level.theme, advanced: level.id > 0)
            precondition(Set(pieces.slopes.map(\.cell)).count == pieces.slopes.count)
            for slope in pieces.slopes {
                precondition(slope.cell > 0 && slope.cell < maze.cells.count - 1)
                precondition(!maze.hasWall(slope.cell, slope.downhill) && !maze.hasWall(slope.cell, slope.downhill.opposite))
            }
        }
        print("PASS: 12 level art references, six marble sprites, deterministic random art, traversable slopes")
    }
}
