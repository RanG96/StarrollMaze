// SpriteKit scene contract checks. Actual rolling/collision feel is verified on device.
import SpriteKit
import UIKit

@main struct PhysicsChecks {
    static func main() {
        let scene = MazeScene()
        // Check the actual scene node across same-theme switches and rotation,
        // not just the model's asset name or the existence of PNG files.
        var previousArtwork: SKNode?
        for index in [8, 9, 8, 9] {
            let selection = MazeLevel.all[index]
            scene.load(selection.maze, theme: selection.theme, advanced: true, artAsset: selection.artAsset, wallStyle: selection.wallStyle)
            precondition(scene.childNode(withName: "wallMaterial")?.userData?["style"] as? Int == selection.wallStyle.rawValue)
            let artwork = scene.childNode(withName: "levelArtwork") as! SKSpriteNode
            precondition(artwork.userData?["asset"] as? String == selection.artAsset)
            precondition(artwork.texture != nil && artwork.alpha >= 0.25)
            precondition(scene.children.filter { $0.name == "levelArtwork" }.count == 1)
            precondition(previousArtwork == nil || previousArtwork?.parent == nil)
            previousArtwork = artwork
            scene.setLandscape(true)
            precondition(scene.childNode(withName: "levelArtwork")?.userData?["asset"] as? String == selection.artAsset)
            precondition(scene.childNode(withName: "wallMaterial")?.userData?["style"] as? Int == selection.wallStyle.rawValue)
            scene.setLandscape(false)
            precondition(scene.childNode(withName: "levelArtwork")?.userData?["asset"] as? String == selection.artAsset)
        }
        let level = MazeLevel.all.last!
        scene.load(level.maze, theme: level.theme, advanced: true)
        var ball = scene.childNode(withName: "ball")!
        precondition(ball.physicsBody?.usesPreciseCollisionDetection == true)
        precondition(ball.physicsBody?.collisionBitMask == 2)
        scene.setTilt(CGPoint(x: 0.2, y: -0.2))
        scene.update(1)
        precondition(scene.physicsWorld.gravity.dx > 0 && scene.physicsWorld.gravity.dy < 0)
        scene.setTilt(.zero)
        let slope = MazeFeatures(maze: level.maze, theme: level.theme, advanced: true).slopes.first!
        let cell: CGFloat = 500 / CGFloat(level.columns)
        ball.position = CGPoint(x: 32+(CGFloat(slope.cell % level.columns)+0.5)*cell,
                                y: scene.size.height-32-(CGFloat(slope.cell / level.columns)+0.5)*cell)
        scene.update(1.1)
        precondition(abs(scene.physicsWorld.gravity.dx-CGFloat(slope.acceleration.x)) < 0.001)
        precondition(abs(scene.physicsWorld.gravity.dy-CGFloat(slope.acceleration.y)) < 0.001)
        // Spring: entering the pad launches the marble (sprite grows, body radius stays), then it lands.
        let springLevel = MazeLevel.all[1]
        scene.load(springLevel.maze, theme: springLevel.theme, advanced: true)
        let springBall = scene.childNode(withName: "ball") as! SKSpriteNode
        let spring = MazeFeatures(maze: springLevel.maze, theme: springLevel.theme, advanced: true).pads.first { $0.kind == .spring }!
        let springCell: CGFloat = 500 / CGFloat(springLevel.columns)
        springBall.position = CGPoint(x: 32+(CGFloat(spring.cell % springLevel.columns)+0.5)*springCell,
                                      y: scene.size.height-32-(CGFloat(spring.cell / springLevel.columns)+0.5)*springCell)
        let restingWidth = springBall.size.width
        scene.update(3); scene.update(3.1); scene.didSimulatePhysics()
        precondition(springBall.size.width > restingWidth*1.05, "Spring lifts the marble")
        precondition(hypot(springBall.physicsBody!.velocity.dx, springBall.physicsBody!.velocity.dy) > springCell*2.5, "Spring launches forward")
        for i in 1...60 { scene.update(3.1 + Double(i)/60) }
        scene.didSimulatePhysics()
        precondition(abs(springBall.size.width-restingWidth) < 0.01, "Marble lands back on the floor")
        func place(_ node: SKNode, _ index: Int, _ selection: MazeLevel) {
            let c: CGFloat = 500 / CGFloat(selection.columns)
            node.position = CGPoint(x: 32+(CGFloat(index % selection.columns)+0.5)*c, y: scene.size.height-32-(CGFloat(index / selection.columns)+0.5)*c)
        }
        // Gate: solid until the marble rolls over the matching floor switch.
        let farm = MazeLevel.all[1]
        scene.load(farm.maze, theme: farm.theme, advanced: true)
        let gate = MazeFeatures(maze: farm.maze, theme: farm.theme, advanced: true).gate!
        precondition(scene.childNode(withName: "gate")?.physicsBody != nil, "Closed gate blocks the passage")
        let farmBall = scene.childNode(withName: "ball")!
        place(farmBall, gate.lever, farm); scene.didSimulatePhysics()
        precondition(scene.childNode(withName: "gate")?.physicsBody == nil, "Switch opens the gate")
        scene.setLandscape(true)
        precondition(scene.childNode(withName: "gate")?.physicsBody == nil, "Rotation keeps the gate open")
        scene.setLandscape(false)
        // Portal: rolling into the entrance moves the marble to the exit.
        let reef = MazeLevel.all[6]
        scene.load(reef.maze, theme: reef.theme, advanced: true)
        let portals = MazeFeatures(maze: reef.maze, theme: reef.theme, advanced: true).portals!
        let reefBall = scene.childNode(withName: "ball")!
        place(reefBall, portals.0, reef); scene.didSimulatePhysics()
        precondition(reefBall.position == scene.childNode(withName: "portalExit")!.position, "Portal moves the marble to its exit")
        // Long tunnel: the marble stays hidden along the whole covered run.
        let tunnel = MazeFeatures(maze: reef.maze, theme: reef.theme, advanced: true).tunnels.first!
        precondition(tunnel.cells.count >= 2)
        for index in tunnel.cells {
            place(reefBall, index, reef); scene.didSimulatePhysics()
            precondition(scene.children.contains { $0 is SKSpriteNode && $0.isHidden }, "Shadow hidden inside the tunnel")
        }
        // Forest pit: rolling into the hole stops the marble so it can be returned to a checkpoint.
        let woods = MazeLevel.all[4]
        scene.load(woods.maze, theme: woods.theme, advanced: true)
        let woodsFeatures = MazeFeatures(maze: woods.maze, theme: woods.theme, advanced: true)
        let pit = woodsFeatures.pits.first!
        let woodsBall = scene.childNode(withName: "ball")!
        place(woodsBall, pit.cell, woods)
        let c: CGFloat = 500 / CGFloat(woods.columns)
        let side: CGVector = pit.side == .east ? CGVector(dx: 1, dy: 0) : pit.side == .west ? CGVector(dx: -1, dy: 0) : pit.side == .north ? CGVector(dx: 0, dy: 1) : CGVector(dx: 0, dy: -1)
        woodsBall.position.x += side.dx*c*0.2; woodsBall.position.y += side.dy*c*0.2
        scene.didSimulatePhysics()
        precondition(woodsBall.physicsBody?.isDynamic == false, "Pit swallows the marble")
        // Safe lane on the opposite side does not.
        scene.load(woods.maze, theme: woods.theme, advanced: true)
        let laneBall = scene.childNode(withName: "ball")!
        place(laneBall, pit.cell, woods)
        laneBall.position.x -= side.dx*c*0.2; laneBall.position.y -= side.dy*c*0.2
        scene.didSimulatePhysics()
        precondition(laneBall.physicsBody?.isDynamic == true, "The far half of a pit corridor is safe")
        // Candy breakable wall is its own solid body; animals' shutter starts open.
        let candy = MazeLevel.all[2]
        scene.load(candy.maze, theme: candy.theme, advanced: true)
        precondition(scene.childNode(withName: "breakable")?.physicsBody != nil, "Breakable wall is solid until smashed")
        scene.load(farm.maze, theme: farm.theme, advanced: true)
        precondition(scene.childNode(withName: "shutter")?.physicsBody == nil, "Shutter starts open")
        // 3.6 s cycle: open for the first 2 s, closed for the rest.
        scene.update(10.0)
        precondition(scene.childNode(withName: "shutter")?.physicsBody != nil, "Shutter closes on its rhythm")
        scene.update(11.0)
        precondition(scene.childNode(withName: "shutter")?.physicsBody == nil, "Shutter reopens")
        scene.load(level.maze, theme: level.theme, advanced: true)
        ball = scene.childNode(withName: "ball")!
        var rewards = 0
        scene.onCollect = { rewards += 1 }
        scene.placeCollectible(at: level.challenge.collectibleCell, emoji: level.collectibleEmoji)
        let prize = scene.childNode(withName: "collectible")!
        ball.position = prize.position
        scene.didSimulatePhysics(); scene.didSimulatePhysics()
        precondition(rewards == 1, "A collectible can only reward once")
        let oldSize = scene.size
        let oldCell: CGFloat = 500/CGFloat(level.columns)
        let oldU = (ball.position.x-32)/oldCell
        let oldV = (oldSize.height-32-ball.position.y)/oldCell
        ball.physicsBody?.velocity = CGVector(dx: 20, dy: -30)
        scene.setLandscape(true)
        let rotated = scene.childNode(withName: "ball")!
        precondition(scene.childNode(withName: "collectible") == nil, "Rotation cannot restore a claimed reward")
        let newCell: CGFloat = 500/CGFloat(level.rows)
        precondition(abs(rotated.position.x-(32+oldV*newCell)) < 0.001)
        precondition(abs(rotated.position.y-(scene.size.height-32-oldU*newCell)) < 0.001)
        precondition(abs(rotated.physicsBody!.velocity.dx-30*newCell/oldCell) < 0.001)
        scene.showHint()
        precondition(scene.childNode(withName: "hint")?.children.isEmpty == false)
        let goal = scene.childNode(withName: "goalStar")!.position
        rotated.position = CGPoint(x: goal.x-newCell*0.50, y: goal.y)
        scene.update(2)
        precondition(rotated.physicsBody?.isDynamic == false, "Goal must capture the ball and begin celebration")
        print("PASS: pit fall and safe lane, breakable wall, shutter rhythm, gate switch, portal, long tunnel cover, spring launch and landing, precise collision configuration, tilt direction, rotation, hints, goal capture")
    }
}
