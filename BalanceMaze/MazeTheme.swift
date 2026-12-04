import Foundation
import simd

enum MazeTheme: Int, CaseIterable, Hashable {
    case animals, candy, forest, ocean, clouds, space
    var title: String {
        switch self {
        case .animals: return String(localized: "动物小镇")
        case .candy: return String(localized: "糖果乐园")
        case .forest: return String(localized: "森林探险")
        case .ocean: return String(localized: "海底世界")
        case .clouds: return String(localized: "云朵城堡")
        case .space: return String(localized: "太空乐园")
        }
    }
    var artAsset: String {
        switch self {
        case .animals: return "ThemeAnimals"
        case .candy: return "ThemeCandy"
        case .forest: return "ThemeForest"
        case .ocean: return "ThemeOcean"
        case .clouds: return "ThemeClouds"
        case .space: return "ThemeSpace"
        }
    }
    var secondArtAsset: String { artAsset.replacingOccurrences(of: "Theme", with: "Level") + "2" }
    var ballAsset: String { artAsset.replacingOccurrences(of: "Theme", with: "Ball") }
    var symbol: String {
        switch self {
        case .animals: return "pawprint.fill"
        case .candy: return "birthday.cake.fill"
        case .forest: return "tree.fill"
        case .ocean: return "fish.fill"
        case .clouds: return "cloud.fill"
        case .space: return "sparkles"
        }
    }
}
/// Traversable features placed on straight corridors.
struct MazeFeatures {
    let slopes: [MazeSlope]
    let tunnels: [MazeTunnel]
    let pads: [MazePad]
    let gate: MazeGate?
    /// One-way: rolling onto the entrance (first) sends the marble ahead to the exit (second).
    let portals: (Int, Int)?
    let shutter: MazeBoundary?
    let fan: MazeFan?
    let attractor: Int?
    let breakable: MazeBoundary?
    let pits: [MazePit]
    let checkpoints: [Int]
    let bridge: MazeBridge?
    var tunnelCells: Set<Int> { Set(tunnels.flatMap(\.cells)) }
    init(maze: Maze, theme: MazeTheme, advanced: Bool) {
        guard advanced else {
            slopes = []; tunnels = []; pads = []; gate = nil; portals = nil
            shutter = nil; fan = nil; attractor = nil; breakable = nil; pits = []; checkpoints = []; bridge = nil
            return
        }
        let route = maze.path(from: 0, to: maze.cells.count - 1)
        // The prize may fall back to a route cell; keep tunnels, slopes and elements off it.
        let prize = MazeChallenge.prizeCell(in: maze)
        func straight(_ index: Int) -> Bool {
            index != prize && maze.neighbors(of: index).count == 2 && (
                (!maze.hasWall(index, .north) && !maze.hasWall(index, .south)) ||
                (!maze.hasWall(index, .east) && !maze.hasWall(index, .west)))
        }
        let candidates = route.dropFirst(2).dropLast(2).filter(straight)
        // The tunnel takes the longest straight run of the route (2-3 cells). With no
        // junction inside, a hidden marble can only come out of the far mouth.
        // A straight cell is passed straight through, so consecutive straight route cells
        // always share one axis.
        var runs: [[Int]] = [], run: [Int] = []
        for cell in route.dropFirst(2).dropLast(2) {
            if straight(cell) { run.append(cell) } else { if run.count >= 2 { runs.append(run) }; run = [] }
        }
        if run.count >= 2 { runs.append(run) }
        let longest = runs.enumerated().max { a, b in
            // Prefer longer, then later (deeper into the level) runs.
            (min(a.element.count, 3), a.offset) < (min(b.element.count, 3), b.offset)
        }?.element
        let tunnelRun = longest.map { run in Array(run.dropFirst(max(0, (run.count - 3) / 2)).prefix(3)) }
        tunnels = tunnelRun.map { [MazeTunnel(cells: $0, horizontal: !maze.hasWall($0[0], .east) && !maze.hasWall($0[0], .west))] } ?? []
        let inTunnel = Set(tunnelRun ?? [])
        let slopeCandidates = candidates.filter { !inTunnel.contains($0) }
        let desired = min(1 + theme.rawValue % 2, slopeCandidates.count)
        slopes = (0..<desired).map { i in
            let index = slopeCandidates[(i + 1) * slopeCandidates.count / (desired + 1)]
            let reverse = (index + theme.rawValue) % 2 == 0
            let direction: Direction = maze.hasWall(index, .north)
                ? (reverse ? .east : .west) : (reverse ? .north : .south)
            return MazeSlope(cell: index, downhill: direction)
        }
        var taken = Set(slopes.map(\.cell)).union(inTunnel).union([prize])
        var gate = theme.hasGate ? Self.placeGate(maze: maze, route: route, taken: &taken) : nil
        let gateIndex = gate.flatMap { g in route.firstIndex(of: g.cell) } ?? route.count
        var portals = theme.hasPortals ? Self.placePortals(maze: maze, route: route, before: gateIndex, taken: &taken) : nil
        let elements = theme.elements
        func step(_ i: Int) -> Direction { Self.direction(maze, route[i], route[i + 1]) }
        func straightAt(_ i: Int) -> Bool { straight(route[i]) }
        // Shutter: a fence on the boundary between two straight route cells that opens and closes on a timer.
        if elements.contains(.shutter), route.count > 10,
           let i = Self.nearest(route.count * 9 / 20, in: route, taken: taken, accept: { straightAt($0) && straightAt($0 + 1) && !taken.contains(route[$0 + 1]) }) {
            shutter = MazeBoundary(cell: route[i], direction: step(i)); taken.formUnion([route[i - 1], route[i], route[i + 1]])
        } else { shutter = nil }
        // Fan: two straight cells where the wind blows back against the route.
        if elements.contains(.fan), route.count > 10,
           let i = Self.nearest(route.count / 2, in: route, taken: taken, accept: { straightAt($0) && straightAt($0 + 1) && !taken.contains(route[$0 + 1]) }) {
            fan = MazeFan(cells: [route[i], route[i + 1]], direction: step(i).opposite); taken.formUnion([route[i], route[i + 1]])
        } else { fan = nil }
        // Cloud bridge: crumbles if the marble lingers; a fall returns it to the cell before.
        if elements.contains(.bridge), route.count > 10,
           let i = Self.nearest(route.count * 7 / 10, in: route, taken: taken, accept: straightAt) {
            bridge = MazeBridge(cell: route[i], retreat: route[i - 1]); taken.formUnion([route[i - 1], route[i]])
        } else { bridge = nil }
        // Pits hug one wall of a straight corridor, leaving a lane; a checkpoint flag precedes each.
        var pits: [MazePit] = [], checkpoints: [Int] = []
        if elements.contains(.pits), route.count > 12 {
            for (k, fraction) in [0.35, 0.7].enumerated() {
                guard let i = Self.nearest(Int(Double(route.count) * fraction), in: route, taken: taken, accept: { $0 >= 4 && straightAt($0) }) else { continue }
                let axis = step(i)
                let sides: [Direction] = axis == .north || axis == .south ? [.east, .west] : [.north, .south]
                pits.append(MazePit(cell: route[i], side: sides[k % 2]))
                taken.formUnion([route[i - 1], route[i - 2], route[i], route[i + 1]])
                if let flag = (3...6).map({ i - $0 }).first(where: { $0 >= 1 && !taken.contains(route[$0]) }) {
                    checkpoints.append(route[flag]); taken.insert(route[flag])
                }
            }
        }
        self.pits = pits; self.checkpoints = checkpoints
        // Whirlpool / black hole: a dead end beside the route that tugs the marble off course.
        if elements.contains(.attractor) {
            let onRoute = Set(route), goal = maze.cells.count - 1, lever = gate?.lever
            let index = Dictionary(uniqueKeysWithValues: route.enumerated().map { ($1, $0) })
            let spots = maze.cells.indices.filter { c in
                !onRoute.contains(c) && c != prize && c != lever && maze.neighbors(of: c).count == 1
                    // The pull reaches the route cell beside the hole; keep slopes, pads and portals
                    // off it so forces never stack past the weakest full tilt.
                    && maze.neighbors(of: c).allSatisfy { onRoute.contains($0) && $0 != goal && $0 != 0 && !taken.contains($0) }
            }
            attractor = spots.min { a, b in
                abs(index[maze.neighbors(of: a)[0]]! - route.count / 2) < abs(index[maze.neighbors(of: b)[0]]! - route.count / 2)
            }
            if let attractor { taken.formUnion(maze.neighbors(of: attractor)) }
        } else { attractor = nil }
        breakable = elements.contains(.breakable) && gate == nil ? Self.placeBreakable(maze: maze, routeLength: route.count) : nil
        pads = Self.placePads(maze: maze, route: route, theme: theme, used: taken)
        // Safety net: drop a blocking element rather than ship a map that cannot be finished.
        if portals != nil, !Self.solvable(maze: maze, gate: gate, portals: portals, breakable: breakable, prize: prize) { portals = nil }
        if gate != nil, !Self.solvable(maze: maze, gate: gate, portals: portals, breakable: breakable, prize: prize) { gate = nil }
        self.gate = gate; self.portals = portals
    }

    /// Exhaustive check over (cell, gate open) states: the goal and the prize can be reached,
    /// and no reachable state is a trap that has lost the way to the goal.
    /// Slopes, currents, fans and attractors stay below the weakest full tilt, pits and the
    /// cloud bridge only send the marble back, and pads only fire forward, so the gate and the
    /// one-way portal are what can change connectivity. The breakable wall is optional: the
    /// map must work whether or not it is smashed.
    static func solvable(maze: Maze, gate: MazeGate?, portals: (Int, Int)?, breakable: MazeBoundary?, prize: Int) -> Bool {
        let goal = maze.cells.count - 1
        func next(_ cell: Int, _ d: Direction) -> Int {
            switch d {
            case .north: return cell - maze.columns
            case .south: return cell + maze.columns
            case .east: return cell + 1
            case .west: return cell - 1
            }
        }
        func check(smashed: Bool) -> Bool {
            let count = maze.cells.count * 2
            func id(_ cell: Int, _ open: Bool) -> Int { cell * 2 + (open ? 1 : 0) }
            let barred = gate.map { (a: $0.cell, b: next($0.cell, $0.direction)) }
            let shortcut = smashed ? breakable.map { (a: $0.cell, b: next($0.cell, $0.direction)) } : nil
            var reached = Array(repeating: false, count: count)
            var reverse = Array(repeating: [Int](), count: count)
            let first = id(0, gate?.lever == 0)
            var queue = [first], head = 0
            reached[first] = true
            while head < queue.count {
                let state = queue[head]; head += 1
                let cell = state / 2, open = state % 2 == 1
                guard cell != goal else { continue }
                var targets = maze.neighbors(of: cell)
                if let shortcut { if cell == shortcut.a { targets.append(shortcut.b) } else if cell == shortcut.b { targets.append(shortcut.a) } }
                for n in targets {
                    if !open, let barred, (cell == barred.a && n == barred.b) || (cell == barred.b && n == barred.a) { continue }
                    let landing = portals.map { n == $0.0 ? $0.1 : n } ?? n
                    let s = id(landing, open || landing == gate?.lever)
                    reverse[s].append(state)
                    if !reached[s] { reached[s] = true; queue.append(s) }
                }
            }
            // Walk back from the goal to mark every state that can still finish.
            var finishes = Array(repeating: false, count: count)
            var stack = [id(goal, false), id(goal, true)].filter { reached[$0] }
            stack.forEach { finishes[$0] = true }
            while let state = stack.popLast() {
                for p in reverse[state] where !finishes[p] { finishes[p] = true; stack.append(p) }
            }
            guard reached[id(prize, false)] || reached[id(prize, true)] else { return false }
            return (0..<count).allSatisfy { !reached[$0] || finishes[$0] }
        }
        return check(smashed: false) && (breakable == nil || check(smashed: true))
    }

    static func direction(_ maze: Maze, _ a: Int, _ b: Int) -> Direction {
        switch b - a {
        case -maze.columns: return .north
        case maze.columns: return .south
        case 1: return .east
        default: return .west
        }
    }
    static func distances(_ maze: Maze, from start: Int) -> [Int] {
        var result = Array(repeating: Int.max, count: maze.cells.count)
        result[start] = 0
        var queue = [start], head = 0
        while head < queue.count {
            let c = queue[head]; head += 1
            for n in maze.neighbors(of: c) where result[n] == Int.max { result[n] = result[c] + 1; queue.append(n) }
        }
        return result
    }
    /// The interior wall whose removal shortens the start-to-goal route the most (at least 4 cells).
    private static func placeBreakable(maze: Maze, routeLength: Int) -> MazeBoundary? {
        let goal = maze.cells.count - 1
        let fromStart = distances(maze, from: 0), fromGoal = distances(maze, from: goal)
        var best: (saving: Int, wall: MazeBoundary)?
        for a in maze.cells.indices where a != 0 && a != goal {
            for d in [Direction.east, .south] where maze.hasWall(a, d) {
                let b = d == .east ? a + 1 : a + maze.columns
                guard (d == .east ? a % maze.columns < maze.columns - 1 : a / maze.columns < maze.rows - 1), b != goal else { continue }
                let through = min(fromStart[a] + 1 + fromGoal[b], fromStart[b] + 1 + fromGoal[a])
                let saving = (routeLength - 1) - through
                if saving >= 4 && saving > (best?.saving ?? 0) { best = (saving, MazeBoundary(cell: a, direction: d)) }
            }
        }
        return best?.wall
    }

    /// Route index nearest to `target` whose cell is free and passes `accept`.
    private static func nearest(_ target: Int, in route: [Int], taken: Set<Int>, accept: (Int) -> Bool = { _ in true }) -> Int? {
        (0..<route.count).lazy.flatMap { [target + $0, target - $0] }
            .first { $0 >= 2 && $0 < route.count - 2 && !taken.contains(route[$0]) && accept($0) }
    }

    /// A gate closes one route passage; its switch sits where the marble can reach it
    /// with the gate still closed, preferably a short side branch near the gate.
    private static func placeGate(maze: Maze, route: [Int], taken: inout Set<Int>) -> MazeGate? {
        guard route.count > 8, let i = nearest(route.count * 3 / 5, in: route, taken: taken, accept: { !taken.contains(route[$0 + 1]) }) else { return nil }
        let from = route[i], to = route[i + 1]
        let direction = Direction.allCases.first { d in
            switch d {
            case .north: return to == from - maze.columns
            case .south: return to == from + maze.columns
            case .east: return to == from + 1
            case .west: return to == from - 1
            }
        }!
        let goal = maze.cells.count - 1, prize = MazeChallenge.prizeCell(in: maze)
        var reachable: Set<Int> = [0], queue = [0], head = 0
        while head < queue.count {
            let current = queue[head]; head += 1
            for next in maze.neighbors(of: current) where next != goal && !(current == from && next == to) && reachable.insert(next).inserted {
                queue.append(next)
            }
        }
        let onRoute = Set(route)
        let branches = reachable.filter { $0 != 0 && $0 != prize && !onRoute.contains($0) && maze.neighbors(of: $0).count == 1 }
        // Fallback: a free route cell before the gate, never inside a tunnel or on a slope.
        guard let lever = branches.min(by: { maze.path(from: from, to: $0).count < maze.path(from: from, to: $1).count })
            ?? nearest(i - 3, in: route, taken: taken, accept: { $0 < i - 1 }).map({ route[$0] }) else { return nil }
        // Keep pads off the cells either side of the gate so nothing launches into it.
        taken.formUnion([route[i - 1], from, to, lever])
        return MazeGate(cell: from, direction: direction, lever: lever)
    }

    /// A one-way portal pair on the route: the entrance sends the marble ahead to the exit.
    /// The entrance is a plain corridor cell, since it swallows anything that hangs off it,
    /// and the exit always lies further along, so the portal never loops back.
    /// The exit stays before the gate (`before`), so the portal never skips the switch puzzle.
    private static func placePortals(maze: Maze, route: [Int], before limit: Int, taken: inout Set<Int>) -> (Int, Int)? {
        guard route.count > 10,
              let a = nearest(route.count / 5, in: route, taken: taken, accept: { maze.neighbors(of: route[$0]).count == 2 }) else { return nil }
        taken.insert(route[a])
        guard let b = nearest(route.count * 2 / 5, in: route, taken: taken, accept: { $0 > a + 3 && $0 < limit - 1 }) else { taken.remove(route[a]); return nil }
        taken.insert(route[b])
        return (route[a], route[b])
    }

    /// Theme pads sit on the solution route, spaced evenly. Directional pads only use
    /// cells where the route runs straight, so a launch never points into a wall.
    private static func placePads(maze: Maze, route: [Int], theme: MazeTheme, used: Set<Int>) -> [MazePad] {
        guard route.count > 6 else { return [] }
        func step(_ a: Int, _ b: Int) -> Direction? {
            switch b - a {
            case -maze.columns: return .north
            case maze.columns: return .south
            case 1: return .east
            case -1: return .west
            default: return nil
            }
        }
        let count = min(4, 2 + route.count / 16)
        var taken = used, pads: [MazePad] = [], springs = 0
        for k in 0..<count {
            var kind = theme.padMix[k % theme.padMix.count]
            // One spring per level is a treat; more turns the maze into a bounce house.
            if kind == .spring && springs > 0 { kind = theme.padMix[(k + 1) % theme.padMix.count] }
            let target = 2 + (k + 1) * (route.count - 4) / (count + 1)
            let found = nearest(target, in: route, taken: taken) { i in
                guard let forward = step(route[i], route[i + 1]) else { return false }
                return !kind.isDirectional || step(route[i - 1], route[i]) == forward
            }
            guard let i = found, let forward = step(route[i], route[i + 1]) else { continue }
            // Ocean currents alternate with and against the route, so some must be fought.
            let direction = kind == .current && k % 2 == 1 ? forward.opposite : forward
            pads.append(MazePad(cell: route[i], kind: kind, direction: direction))
            if kind == .spring { springs += 1 }
            taken.insert(route[i])
        }
        return pads
    }
}

/// A covered straight run of the route.
struct MazeTunnel {
    let cells: [Int]
    let horizontal: Bool
}
/// The edge of `cell` facing `direction`.
struct MazeBoundary: Equatable {
    let cell: Int
    let direction: Direction
}
struct MazeFan {
    let cells: [Int]
    let direction: Direction
}
/// A hole against the `side` wall of a straight corridor cell.
struct MazePit {
    let cell: Int
    let side: Direction
}
struct MazeBridge {
    let cell: Int
    let retreat: Int
}
/// Theme-specific level elements, beyond the floor pads every theme shares.
enum MazeElement: CaseIterable {
    case gate, portals, shutter, fan, attractor, breakable, pits, bridge
}
/// Bars across the passage leaving `cell` toward `direction`, opened by rolling over `lever`.
struct MazeGate {
    let cell: Int
    let direction: Direction
    let lever: Int
}

/// Special floor pads. Each theme mixes a signature pad with a secondary one.
enum MazePadKind: Int, CaseIterable {
    case spring, boost, current, ice, mud
    var isDirectional: Bool { self == .spring || self == .boost || self == .current }
}
struct MazePad {
    let cell: Int
    let kind: MazePadKind
    let direction: Direction
}
extension MazeTheme {
    /// Pads cycle through this mix; the first entry is the theme's signature pad.
    var padMix: [MazePadKind] {
        switch self {
        case .animals: return [.boost, .spring, .mud]
        case .candy: return [.spring, .mud, .boost]
        case .forest: return [.mud, .spring, .boost]
        case .ocean: return [.current, .spring, .boost]
        case .clouds: return [.ice, .spring, .boost]
        case .space: return [.boost, .ice]
        }
    }
    var signaturePad: MazePadKind { padMix[0] }
    /// Each world has its own pair of special elements on top of the pads.
    var elements: Set<MazeElement> {
        switch self {
        case .animals: return [.gate, .shutter]
        case .candy: return [.portals, .breakable]
        case .forest: return [.gate, .pits]
        case .ocean: return [.portals, .attractor]
        case .clouds: return [.gate, .fan, .bridge]
        case .space: return [.portals, .attractor]
        }
    }
    var hasGate: Bool { elements.contains(.gate) }
    var hasPortals: Bool { elements.contains(.portals) }
    /// Space floats with less rolling resistance; every other world shares the toy tray feel.
    var floorDamping: Double { self == .space ? 0.55 : 0.95 }
}
/// Feedback moments the game layer turns into haptics and sound.
enum MazeFeatureEvent: Equatable {
    case slope, tunnelIn, tunnelOut, spring, land, boost, lever, portal, fall, checkpoint, crack, breakWall
    var intensity: Double {
        switch self {
        case .slope: return 0.25
        case .tunnelIn: return 0.45
        case .tunnelOut: return 0.3
        case .spring: return 0.85
        case .land: return 0.55
        case .boost: return 0.6
        case .lever: return 0.9
        case .portal: return 0.7
        case .fall: return 0.8
        case .checkpoint: return 0.4
        case .crack: return 0.5
        case .breakWall: return 1
        }
    }
}
extension MazeLevel {
    var artAsset: String {
        if let illustrationAsset { return illustrationAsset }
        // Random theme selection uses seed % 6; a separate digit allows both images.
        let variant = (seed / 6) % 2
        return variant == 0 ? theme.artAsset : theme.secondArtAsset
    }
    var theme: MazeTheme {
        selectedTheme ?? (isRandom ? MazeTheme.allCases[Int(seed % UInt64(MazeTheme.allCases.count))] : MazeTheme.allCases[min(id / 2, MazeTheme.allCases.count - 1)])
    }
}

// Rules are independent of SpriteKit so their boundaries can be checked without a simulator.
enum MazePlayRules {
    static func goalReached(distance: Double, ballRadius: Double, goalRadius: Double) -> Bool { distance <= ballRadius + goalRadius }
    /// Springs and boosts only fire for a marble heading their way. Rolling back over one
    /// does nothing, so a pad never turns into a one-way valve that cuts off the lever or prize.
    static func padLaunches(alongSpeed: Double) -> Bool { alongSpeed >= 0 }
}
struct MazeSlope {
    let cell: Int
    let downhill: Direction
    // In SpriteKit gravity units: clearly felt, yet below the weakest full tilt (about 4.2),
    // so every slope can still be climbed against.
    static let strength = 3.0
    var acceleration: SIMD2<Double> {
        switch downhill {
        case .north: return SIMD2(0, Self.strength)
        case .east: return SIMD2(Self.strength, 0)
        case .south: return SIMD2(0, -Self.strength)
        case .west: return SIMD2(-Self.strength, 0)
        }
    }
    /// Offset along the downhill axis in cells, centre is 0, downhill edge is +0.5.
    /// Height is 1 at the top lip and 0 at the bottom, used for depth cues.
    static func height(along offset: Double) -> Double { max(0, min(1, 0.5 - offset)) }
    /// Force fades in over the slope's lips so there is no sudden kick at the edges.
    static func weight(along offset: Double) -> Double { max(0, min(1, (0.5 - abs(offset)) / 0.14)) }
}


/// Visual rolling orientation, independent of the stable 2D collision body.
struct MarbleRoll {
    private(set) var orientation = SIMD4<Double>(0, 0, 0, 1)
    mutating func move(dx: Double, dy: Double, radius: Double) {
        guard dx.isFinite, dy.isFinite, radius.isFinite, radius > 0 else { return }
        let distance = hypot(dx, dy)
        guard distance > 0, distance.isFinite else { return }
        let rotation = simd_quatd(angle: distance/radius, axis: SIMD3(-dy/distance, dx/distance, 0))
        orientation = simd_normalize((rotation * simd_quatd(vector: orientation)).vector)
    }
    mutating func transpose() {
        orientation = SIMD4(-orientation.y, -orientation.x, -orientation.z, orientation.w)
    }
}

struct MazeImpactCounter {
    private(set) var count = 0
    private var lastTime = -Double.infinity
    mutating func record(impulse: Double, time: Double) -> Bool {
        // Brushing along a wall while steering is normal play; only clear knocks count.
        guard impulse > 0.15, time - lastTime >= 0.5 else { return false }
        lastTime = time; count += 1
        return true
    }
}

struct MazeChallenge {
    /// Reaching the goal immediately ends play, so branches beyond it are ineligible.
    /// Without an eligible branch, use the middle of the start-to-goal route.
    static func prizeCell(in board: Maze) -> Int {
        let route = Set(board.path(from: 0, to: board.cells.count - 1))
        let goal = board.cells.count - 1
        let candidates = (1..<goal).filter {
            !route.contains($0) && board.neighbors(of: $0).count == 1
                && !board.path(from: 0, to: $0).contains(goal)
        }
        return candidates.max { board.path(from: 0, to: $0).count < board.path(from: 0, to: $1).count }
            ?? board.path(from: 0, to: board.cells.count - 1)[route.count / 2]
    }
    let collectibleCell: Int
    let targetTime: Double
    let impactLimit: Int
    func stars(elapsed: Double, impacts: Int, collected: Bool) -> Int {
        guard collected else { return 1 }
        return elapsed <= targetTime && impacts <= impactLimit ? 3 : 2
    }
    func score(elapsed: Double, impacts: Int, collected: Bool) -> Int {
        1000 + (collected ? 300 : 0) + Int(max(0, min(1, 1 - elapsed / targetTime)) * 500) - min(400, max(0, impacts) * 20)
    }
}

extension MazeLevel {
    var collectibleName: String {
        switch theme {
        case .animals: return String(localized: "小饼干")
        case .candy: return String(localized: "棉花糖")
        case .forest: return String(localized: "蘑菇")
        case .ocean: return String(localized: "贝壳")
        case .clouds: return String(localized: "彩虹")
        case .space: return String(localized: "星球碎片")
        }
    }
    var collectibleEmoji: String { ["🍪", "🍭", "🍄", "🐚", "🌈", "💎"][theme.rawValue] }
    var challenge: MazeChallenge {
        let board = maze
        let cell = MazeChallenge.prizeCell(in: board)
        let distance = board.path(from: 0, to: cell).count + board.path(from: cell, to: board.cells.count - 1).count - 2
        let allowances: [Double] = [2.8, 2.7, 2.7, 2.6, 2.6, 2.5, 2.5, 2.4, 2.4, 2.3, 2.3, 2.2]
        let perCell = isRandom ? 2.5 : allowances[id]
        return MazeChallenge(collectibleCell: cell, targetTime: max(45, ceil(Double(distance) * perCell + 15)), impactLimit: max(8, distance / 4))
    }
}

/// Wall construction is selected per level, independently of its illustration.
enum MazeWallStyle: Int, CaseIterable {
    case oak, carrot, marshmallow, pudding, mushroom, vine
    case coral, shell, cloud, castle, lunar, galaxy
    static func random(theme: MazeTheme, seed: UInt64) -> MazeWallStyle {
        allCases[theme.rawValue * 2 + Int((seed / 6) % 2)]
    }
}
