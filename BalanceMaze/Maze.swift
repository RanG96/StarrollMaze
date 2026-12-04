import Foundation

enum Direction: Int, CaseIterable {
    case north = 1, east = 2, south = 4, west = 8
    var opposite: Direction {
        switch self { case .north: return .south; case .east: return .west; case .south: return .north; case .west: return .east }
    }
}

/// A seeded perfect maze. Row zero is the top of the board.
struct Maze {
    let columns: Int
    let rows: Int
    private(set) var cells: [Int]

    init(columns: Int, rows: Int, seed: UInt64, branching: Bool = false) {
        self.init(columns: columns, rows: rows, seed: seed, branchChance: 0)
        guard branching else { return }
        var best = quality
        // A fixed-size candidate pool keeps generation bounded and seed-reproducible.
        for attempt in 1...24 {
            let candidate = Maze(columns: columns, rows: rows,
                                 seed: seed &+ UInt64(attempt) &* 0x9e3779b97f4a7c15,
                                 branchChance: [6, 12, 18][(attempt - 1) % 3])
            let score = candidate.quality
            if score > best { self = candidate; best = score }
        }
    }

    private var quality: Int {
        let route = path(from: 0, to: cells.count - 1)
        let junctions = cells.indices.filter { neighbors(of: $0).count >= 3 }.count
        let decisions = route.filter { neighbors(of: $0).count >= 3 }.count
        let minimum = max(columns + rows - 1, cells.count / 4)
        return decisions * 8 + junctions * 2 + min(route.count, cells.count / 2)
            - max(0, minimum - route.count) * 10
    }

    private init(columns: Int, rows: Int, seed: UInt64, branchChance: Int) {
        precondition(columns > 0 && rows > 0)
        self.columns = columns; self.rows = rows
        cells = Array(repeating: 15, count: columns * rows)
        var random = SeededRandom(state: seed)
        var visited: Set<Int> = [0]
        var active = [0]
        while !active.isEmpty {
            let pick = branchChance > 0 && random.next() % 100 < UInt64(branchChance)
                ? Int(random.next() % UInt64(active.count)) : active.count - 1
            let current = active[pick]
            let candidates = Direction.allCases.compactMap { direction -> (Direction, Int)? in
                guard let next = adjacent(current, direction), !visited.contains(next) else { return nil }
                return (direction, next)
            }
            guard !candidates.isEmpty else {
                if branchChance == 0 { active.removeLast() }
                else { active.swapAt(pick, active.count - 1); active.removeLast() }
                continue
            }
            let (direction, next) = candidates[Int(random.next() % UInt64(candidates.count))]
            cells[current] &= ~direction.rawValue
            cells[next] &= ~direction.opposite.rawValue
            visited.insert(next); active.append(next)
        }
    }

    func transposed() -> Maze {
        var result = Maze(columns: rows, rows: columns, seed: 1)
        for index in cells.indices {
            let mapped = (index % columns) * rows + index / columns
            var walls = 0
            for (old, new): (Direction, Direction) in [(.north, .west), (.west, .north), (.east, .south), (.south, .east)] {
                if hasWall(index, old) { walls |= new.rawValue }
            }
            result.cells[mapped] = walls
        }
        return result
    }

    func hasWall(_ cell: Int, _ direction: Direction) -> Bool { cells[cell] & direction.rawValue != 0 }

    private func adjacent(_ cell: Int, _ direction: Direction) -> Int? {
        let col = cell % columns, row = cell / columns
        switch direction {
        case .north: return row > 0 ? cell - columns : nil
        case .east: return col < columns - 1 ? cell + 1 : nil
        case .south: return row < rows - 1 ? cell + columns : nil
        case .west: return col > 0 ? cell - 1 : nil
        }
    }

    func neighbors(of cell: Int) -> [Int] {
        guard cells.indices.contains(cell) else { return [] }
        return Direction.allCases.compactMap { hasWall(cell, $0) ? nil : adjacent(cell, $0) }
    }

    func path(from start: Int, to goal: Int) -> [Int] {
        guard cells.indices.contains(start), cells.indices.contains(goal) else { return [] }
        var parent = [start: start]
        var queue = [start], head = 0
        while head < queue.count {
            let current = queue[head]; head += 1
            if current == goal { break }
            for next in neighbors(of: current) where parent[next] == nil {
                parent[next] = current; queue.append(next)
            }
        }
        guard parent[goal] != nil else { return [] }
        var route = [goal]
        while route.last! != start { route.append(parent[route.last!]!) }
        return route.reversed()
    }
}

private struct SeededRandom {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var value = state
        value = (value ^ (value >> 30)) &* 0xbf58476d1ce4e5b9
        value = (value ^ (value >> 27)) &* 0x94d049bb133111eb
        return value ^ (value >> 31)
    }
}

/// Entry gate shared by the menu, countdown and gameplay clock.
struct GameStartFlow {
    private(set) var inMenu = true
    private(set) var countdown: Int?
    var isPlaying: Bool { !inMenu && countdown == nil }

    mutating func begin() { inMenu = false; countdown = 3 }
    mutating func returnToMenu() { inMenu = true; countdown = nil }
    mutating func advance() {
        guard let value = countdown else { return }
        countdown = value > 0 ? value - 1 : nil
    }
}
