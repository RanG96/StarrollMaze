import Foundation

enum RandomDifficulty: String, CaseIterable, Identifiable {
    case easy, medium, hard
    var id: String { rawValue }
    var title: String {
        switch self {
        case .easy: return String(localized: "轻松")
        case .medium: return String(localized: "进阶")
        case .hard: return String(localized: "挑战")
        }
    }
    var dimensions: (Int, Int) {
        switch self { case .easy: return (7, 11); case .medium: return (10, 16); case .hard: return (13, 21) }
    }
}

struct MazeLevel: Identifiable {
    let id: Int
    let title: String
    let subtitle: String
    let columns: Int
    let rows: Int
    let seed: UInt64
    var illustrationAsset: String? = nil
    var fixedWallStyle: MazeWallStyle? = nil
    var wallStyle: MazeWallStyle { fixedWallStyle ?? .random(theme: theme, seed: seed) }
    var selectedTheme: MazeTheme? = nil
    var randomDifficulty: RandomDifficulty? = nil
    var isRandom: Bool { randomDifficulty != nil }
    // Separate current layouts from old records; each random seed has its own record.
    var scoreKey: String { isRandom ? "best.random.v4.\(theme.rawValue).\(columns)x\(rows).\(seed)" : "best.\(id == 2 ? "v5" : "v4").\(id)" }
    var maze: Maze { Maze(columns: columns, rows: rows, seed: seed, branching: isRandom ? randomDifficulty != .easy : id >= 2) }

    static let all: [MazeLevel] = {
        let names = [
            String(localized: "小熊出发"), String(localized: "小兔绕绕"), String(localized: "棉花糖小径"),
            String(localized: "布丁大冒险"), String(localized: "蘑菇小径"), String(localized: "森林藏宝图"),
            String(localized: "珊瑚花园"), String(localized: "珊瑚藏宝湾"), String(localized: "云朵阶梯"),
            String(localized: "天空城堡"), String(localized: "星球漫步"), String(localized: "银河迷宫")
        ]
        // Explicit associations keep illustration subjects aligned with each level,
        // independently of theme order, localized titles, or numeric parity.
        let illustrations = [
            "ThemeAnimals", "LevelAnimals2", "ThemeCandy", "LevelCandy2",
            "ThemeForest", "LevelForest2", "ThemeOcean", "LevelOcean2",
            "LevelClouds2", "LevelSkyCastle", "ThemeSpace", "LevelSpace2"
        ]
        let walls: [MazeWallStyle] = [.oak, .carrot, .marshmallow, .pudding, .mushroom, .vine,
                                      .coral, .shell, .cloud, .castle, .lunar, .galaxy]
        return names.enumerated().map { index, name in
            let columns = 6 + index * 7 / 11
            let subtitle = String(localized: index < 3 ? "轻松出发" : index < 7 ? "弯弯绕绕" : "小小探险家")
            return MazeLevel(id: index, title: name, subtitle: subtitle, columns: columns, rows: columns * 3 / 2 + 1, seed: UInt64(120 + index * 97), illustrationAsset: illustrations[index], fixedWallStyle: walls[index])
        }
    }()

    /// Story levels open in order: the next one needs at least one star on the one before.
    /// Random maps are always open, and a level already cleared stays open for earlier players.
    static func isUnlocked(_ level: MazeLevel, stars: (MazeLevel) -> Int) -> Bool {
        level.isRandom || level.id <= 0 || stars(level) >= 1 || stars(all[level.id - 1]) >= 1
    }

    static func random(difficulty: RandomDifficulty, seed: UInt64, theme: MazeTheme? = nil) -> MazeLevel {
        let (columns, rows) = difficulty.dimensions
        return MazeLevel(id: -1, title: String(localized: "神秘探险岛"), subtitle: String(format: NSLocalizedString("随机 · %@", comment: "Random maze subtitle"), difficulty.title), columns: columns, rows: rows, seed: seed, selectedTheme: theme, randomDifficulty: difficulty)
    }
}

enum GameSettings {
    static func sensitivity(in defaults: UserDefaults) -> Double {
        // Previous users needed the old maximum. Upgrade once, then respect new choices.
        guard defaults.bool(forKey: "sensitivity.v2") else { return 1.6 }
        let value = defaults.object(forKey: "sensitivity") as? Double ?? 1.6
        return value.isFinite ? min(2.5, max(0.5, value)) : 1.6
    }
    static func musicEnabled(in defaults: UserDefaults) -> Bool { defaults.object(forKey: "music") as? Bool ?? true }
}
