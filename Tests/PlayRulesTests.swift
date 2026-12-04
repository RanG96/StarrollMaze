import Foundation
@main struct PlayRulesTests {
    static func assertPrizeReachableBeforeGoal(_ level: MazeLevel) {
        let maze = level.maze
        let goal = maze.cells.count - 1
        // Model automatic completion by removing the goal from traversable cells.
        var reachable: Set<Int> = [0]
        var queue = [0], head = 0
        while head < queue.count {
            let current = queue[head]; head += 1
            for next in maze.neighbors(of: current) where next != goal && reachable.insert(next).inserted {
                queue.append(next)
            }
        }
        precondition(reachable.contains(level.challenge.collectibleCell),
                     "Prize requires crossing the automatic finish: level \(level.id), seed \(level.seed)")
    }
    static func main() {
        precondition(MazePlayRules.goalReached(distance: 0.50, ballRadius: 0.195, goalRadius: 0.33), "Touching the visible goal halo must win immediately")
        precondition(MazePlayRules.goalReached(distance: 0.525, ballRadius: 0.195, goalRadius: 0.33), "Tangency counts as reaching the goal")
        precondition(!MazePlayRules.goalReached(distance: 0.526, ballRadius: 0.195, goalRadius: 0.33), "Outside the halo must not win")
        for level in MazeLevel.all {
            let maze = level.maze
            let features = MazeFeatures(maze: maze, theme: level.theme, advanced: level.id != 0)
            precondition(Set(features.slopes.map(\.cell)).count == features.slopes.count)
            for slope in features.slopes {
                precondition(slope.cell > 0 && slope.cell < maze.cells.count - 1)
                precondition(!maze.hasWall(slope.cell, slope.downhill), "Downhill must follow an open passage")
                precondition(!maze.hasWall(slope.cell, slope.downhill.opposite), "Uphill must follow an open passage")
                let force = slope.acceleration
                // Weakest full tilt is 0.65 * 13 * 0.5 (minimum sensitivity); slopes must stay climbable.
                precondition(abs(force.x) + abs(force.y) >= 2 && abs(force.x) + abs(force.y) < 0.65 * 13 * 0.5, "Slope must be felt yet climbable")
            }
        }
        for level in MazeLevel.all {
            assertPrizeReachableBeforeGoal(level)
            let challenge = level.challenge
            let maze = level.maze
            precondition(challenge.collectibleCell > 0 && challenge.collectibleCell < maze.cells.count - 1)
            precondition(!maze.path(from: 0, to: challenge.collectibleCell).isEmpty)
            precondition(challenge.stars(elapsed: challenge.targetTime, impacts: challenge.impactLimit, collected: true) == 3)
            precondition(challenge.stars(elapsed: challenge.targetTime + 0.1, impacts: 0, collected: true) == 2)
            precondition(challenge.stars(elapsed: 0, impacts: challenge.impactLimit + 1, collected: true) == 2)
            precondition(challenge.stars(elapsed: 0, impacts: 0, collected: false) == 1)
            precondition(challenge.score(elapsed: 0, impacts: 10000, collected: false) > 0)
            precondition(challenge.score(elapsed: 0, impacts: 0, collected: true) > challenge.score(elapsed: 0, impacts: 1, collected: true))
            let features = MazeFeatures(maze: maze, theme: level.theme, advanced: true)
            precondition(features.tunnelCells.isDisjoint(with: Set(features.slopes.map(\.cell))))
        }
        let candy = MazeLevel.all[2]
        precondition(!candy.maze.path(from: 0, to: candy.maze.cells.count - 1).contains(candy.challenge.collectibleCell), "Cotton candy must reward a detour")
        for difficulty in RandomDifficulty.allCases {
            for seed in 1...100 {
                let level = MazeLevel.random(difficulty: difficulty, seed: UInt64(seed))
                assertPrizeReachableBeforeGoal(level)
                let challenge = level.challenge
                precondition(challenge.collectibleCell > 0 && challenge.collectibleCell < level.maze.cells.count - 1)
                precondition(challenge.targetTime >= 45 && challenge.impactLimit >= 5)
            }
        }
        var impacts = MazeImpactCounter()
        precondition(!impacts.record(impulse: 0.01, time: 1))
        precondition(impacts.record(impulse: 0.2, time: 1))
        precondition(!impacts.record(impulse: 0.2, time: 1.1))
        precondition(impacts.record(impulse: 0.2, time: 1.5))
        precondition(impacts.count == 2)
        let final = MazeLevel.all.last!
        precondition(!MazeFeatures(maze: final.maze, theme: final.theme, advanced: true).slopes.isEmpty)
        precondition(MazeSlope(cell: 1, downhill: .north).acceleration.y > 0)
        precondition(MazeSlope(cell: 1, downhill: .south).acceleration.y < 0)
        precondition(MazeSlope(cell: 1, downhill: .east).acceleration.x > 0)
        precondition(MazeSlope(cell: 1, downhill: .west).acceleration.x < 0)
        precondition(MazeSlope.weight(along: 0) == 1 && MazeSlope.weight(along: 0.5) == 0 && MazeSlope.weight(along: -0.5) == 0, "Slope force fades in at both lips")
        precondition(MazeSlope.height(along: -0.5) == 1 && MazeSlope.height(along: 0.5) == 0)
        for level in MazeLevel.all.dropFirst() {
            let maze = level.maze
            let features = MazeFeatures(maze: maze, theme: level.theme, advanced: true)
            let route = maze.path(from: 0, to: maze.cells.count - 1)
            var used = Set(features.slopes.map(\.cell)).union(features.tunnelCells)
            if let gate = features.gate { used.formUnion([gate.cell, gate.lever]) }
            if let portals = features.portals { used.formUnion([portals.0, portals.1]) }
            precondition(features.pads.filter { $0.kind == .spring }.count <= 1, "At most one spring: level \(level.id)")
            for tunnel in features.tunnels {
                precondition(tunnel.cells.count >= 2 && tunnel.cells.count <= 3, "Tunnel is 2-3 cells: level \(level.id)")
                for cell in tunnel.cells {
                    precondition(route.contains(cell) && maze.neighbors(of: cell).count == 2, "Tunnel has no hidden junction")
                    precondition(tunnel.horizontal ? !maze.hasWall(cell, .east) && !maze.hasWall(cell, .west)
                                                   : !maze.hasWall(cell, .north) && !maze.hasWall(cell, .south))
                }
            }
            if let gate = features.gate {
                // Solvable: the lever is reachable from the start with the gate shut and the goal untouched.
                let goal = maze.cells.count - 1
                let blocked = maze.path(from: gate.cell, to: goal)[1]
                var reach: Set<Int> = [0], queue = [0], head = 0
                while head < queue.count {
                    let c = queue[head]; head += 1
                    for n in maze.neighbors(of: c) where n != goal && !(c == gate.cell && n == blocked) && reach.insert(n).inserted { queue.append(n) }
                }
                precondition(reach.contains(gate.lever), "Lever reachable before the gate: level \(level.id)")
                precondition(!maze.hasWall(gate.cell, gate.direction), "Gate bars an open passage")
                precondition(level.theme.hasGate)
            }
            if let portals = features.portals {
                precondition(portals.0 != portals.1 && route.contains(portals.0) && route.contains(portals.1))
                precondition(level.theme.hasPortals)
            }
            precondition(!features.pads.isEmpty, "Every advanced level has theme pads: level \(level.id)")
            precondition(Set(features.pads.map(\.cell)).count == features.pads.count)
            precondition(features.pads.contains { $0.kind == level.theme.signaturePad }, "Signature pad present: level \(level.id)")
            for pad in features.pads {
                precondition(!used.contains(pad.cell) && pad.cell != 0 && pad.cell != maze.cells.count - 1)
                precondition(route.contains(pad.cell), "Pads sit on the solution route")
                if pad.kind.isDirectional {
                    precondition(!maze.hasWall(pad.cell, pad.direction) && !maze.hasWall(pad.cell, pad.direction.opposite), "Directional pad follows a straight passage")
                }
            }
        }
        precondition(MazeFeatures(maze: MazeLevel.all[0].maze, theme: .animals, advanced: false).pads.isEmpty, "First level stays plain")
        // Unlocking: level N needs one star on level N-1; random maps are always open.
        let starsOnFirstTwo: (MazeLevel) -> Int = { $0.id < 2 ? 1 : 0 }
        precondition(MazeLevel.isUnlocked(MazeLevel.all[0], stars: { _ in 0 }))
        precondition(!MazeLevel.isUnlocked(MazeLevel.all[1], stars: { _ in 0 }))
        precondition(MazeLevel.isUnlocked(MazeLevel.all[2], stars: starsOnFirstTwo))
        precondition(!MazeLevel.isUnlocked(MazeLevel.all[3], stars: starsOnFirstTwo))
        precondition(MazeLevel.isUnlocked(MazeLevel.all[5], stars: { $0.id == 5 ? 2 : 0 }), "A level already cleared stays open")
        precondition(MazeLevel.isUnlocked(.random(difficulty: .hard, seed: 9), stars: { _ in 0 }))
        // Theme elements: each world gets its own set, and none blocks the route.
        for level in MazeLevel.all.dropFirst() {
            let maze = level.maze, route = maze.path(from: 0, to: maze.cells.count - 1)
            let f = MazeFeatures(maze: maze, theme: level.theme, advanced: true)
            let elements = level.theme.elements
            precondition((f.shutter != nil) == elements.contains(.shutter), "Shutter matches theme: level \(level.id)")
            precondition((f.fan != nil) == elements.contains(.fan), "Fan matches theme: level \(level.id)")
            precondition((f.attractor != nil) == elements.contains(.attractor), "Attractor matches theme: level \(level.id)")
            precondition((f.breakable != nil) == elements.contains(.breakable), "Breakable matches theme: level \(level.id)")
            precondition(f.pits.isEmpty != elements.contains(.pits), "Pits match theme: level \(level.id)")
            precondition((f.bridge != nil) == elements.contains(.bridge), "Bridge matches theme: level \(level.id)")
            if let shutter = f.shutter { precondition(!maze.hasWall(shutter.cell, shutter.direction) && route.contains(shutter.cell)) }
            if let fan = f.fan {
                precondition(fan.cells.allSatisfy(route.contains))
                precondition(!maze.hasWall(fan.cells[0], fan.direction) || !maze.hasWall(fan.cells[1], fan.direction), "Fan blows along the corridor")
            }
            if let hole = f.attractor {
                precondition(!route.contains(hole) && maze.neighbors(of: hole).count == 1, "Attractor sits in a dead end off the route")
                precondition(hole != level.challenge.collectibleCell)
            }
            if let wall = f.breakable { precondition(maze.hasWall(wall.cell, wall.direction), "Breakable is a real wall") }
            for pit in f.pits {
                precondition(route.contains(pit.cell) && maze.neighbors(of: pit.cell).count == 2)
                // The pit hugs a side wall, so the opposite half of the corridor is a safe lane.
                precondition(maze.hasWall(pit.cell, pit.side) && maze.hasWall(pit.cell, pit.side.opposite))
            }
            precondition(f.checkpoints.count == f.pits.count && f.checkpoints.allSatisfy(route.contains))
            if let bridge = f.bridge { precondition(maze.neighbors(of: bridge.cell).contains(bridge.retreat)) }
            let special = [f.shutter?.cell, f.attractor, f.bridge?.cell].compactMap { $0 } + (f.fan?.cells ?? []) + f.pits.map(\.cell) + f.checkpoints
            precondition(Set(special).isDisjoint(with: f.pads.map(\.cell)) && Set(special).isDisjoint(with: f.tunnelCells), "Elements never overlap: level \(level.id)")
        }
        // Random maps: every gate's switch is reachable with the gate shut, and tunnels stay 2-3 cells.
        for seed in UInt64(1)...40 {
            for difficulty in RandomDifficulty.allCases {
                let level = MazeLevel.random(difficulty: difficulty, seed: seed)
                let maze = level.maze, goal = maze.cells.count - 1
                let features = MazeFeatures(maze: maze, theme: level.theme, advanced: true)
                precondition(features.tunnels.allSatisfy { (2...3).contains($0.cells.count) })
                precondition(features.pads.filter { $0.kind == .spring }.count <= 1)
                guard let gate = features.gate else { continue }
                let blocked = maze.path(from: gate.cell, to: goal)[1]
                var reach: Set<Int> = [0], queue = [0], head = 0
                while head < queue.count {
                    let c = queue[head]; head += 1
                    for n in maze.neighbors(of: c) where n != goal && !(c == gate.cell && n == blocked) && reach.insert(n).inserted { queue.append(n) }
                }
                precondition(reach.contains(gate.lever), "Random seed \(seed) \(difficulty): lever unreachable")
            }
        }
        // Every map, with all its elements together, can be finished from any state the marble can reach.
        var checked = 0, withGate = 0, withPortals = 0
        func assertSolvable(_ level: MazeLevel) {
            let maze = level.maze, f = MazeFeatures(maze: maze, theme: level.theme, advanced: level.id != 0)
            let prize = level.challenge.collectibleCell
            precondition(MazeFeatures.solvable(maze: maze, gate: f.gate, portals: f.portals, breakable: f.breakable, prize: prize),
                         "Unsolvable: level \(level.id) seed \(level.seed) theme \(level.theme)")
            if let p = f.portals {
                let route = maze.path(from: 0, to: maze.cells.count - 1)
                precondition(route.firstIndex(of: p.0)! < route.firstIndex(of: p.1)!, "Portal sends the marble forward")
                precondition(maze.neighbors(of: p.0).count == 2, "Portal entrance swallows no side branch")
                if let g = f.gate { precondition(route.firstIndex(of: p.1)! < route.firstIndex(of: g.cell)!, "Portal does not skip the gate") }
                withPortals += 1
            }
            if let g = f.gate { precondition(g.lever != g.cell && !f.tunnelCells.contains(g.lever)); withGate += 1 }
            if let hole = f.attractor {
                let beside = Set(maze.neighbors(of: hole))
                precondition(beside.isDisjoint(with: f.pads.map(\.cell)) && beside.isDisjoint(with: f.slopes.map(\.cell)), "Attractor pull never stacks with pads or slopes")
            }
            let occupied = f.pads.map(\.cell) + f.slopes.map(\.cell) + f.pits.map(\.cell) + [f.bridge?.cell, f.portals?.0, f.portals?.1].compactMap { $0 } + (f.fan?.cells ?? [])
            precondition(!occupied.contains(prize) && !f.tunnelCells.contains(prize), "Prize stays clear of elements")
            checked += 1
        }
        MazeLevel.all.forEach(assertSolvable)
        for theme in MazeTheme.allCases {
            for difficulty in RandomDifficulty.allCases {
                for seed in UInt64(1)...60 { assertSolvable(.random(difficulty: difficulty, seed: seed, theme: theme)) }
            }
        }
        precondition(withGate > checked / 3 && withPortals > checked / 3, "Gates and portals are rarely dropped: \(withGate) \(withPortals) of \(checked)")
        precondition(MazePlayRules.padLaunches(alongSpeed: 1) && !MazePlayRules.padLaunches(alongSpeed: -1), "Pads never launch backwards")
        // A portal looping back to the start would trap the marble; the solver must catch it.
        let loopMaze = MazeLevel.all[6].maze, loopRoute = loopMaze.path(from: 0, to: loopMaze.cells.count - 1)
        precondition(!MazeFeatures.solvable(maze: loopMaze, gate: nil, portals: (loopRoute[8], loopRoute[1]), breakable: nil, prize: MazeChallenge.prizeCell(in: loopMaze)), "Backward portal loop is rejected")
        print("PASS: \(checked) maps solvable with all elements (\(withGate) gates, \(withPortals) portals)")
        print("PASS: level unlock rule, theme elements, 120 random gate/tunnel layouts, theme pads on straight route cells, slope fade, goal boundaries, slopes, tunnel separation, 12 level star/score boundaries, candy detour, 300 random challenges and impact debounce")
    }
}
