import SpriteKit
import UIKit

/// A top-down toy board: real 2D collisions, with deliberately drawn depth and highlights.
final class MazeScene: SKScene, SKPhysicsContactDelegate {
    var onCollect: (() -> Void)?
    var onCountedImpact: (() -> Void)?
    var onWin: (() -> Void)?
    var onImpact: ((CGFloat) -> Void)?
    var onFeature: ((MazeFeatureEvent) -> Void)?
    var sensitivity: Double = 1.6
    private var sourceMaze = Maze(columns: 6, rows: 10, seed: 120)
    private var maze = Maze(columns: 6, rows: 10, seed: 120)
    private var theme: MazeTheme = .animals
    private var artAsset = MazeTheme.animals.artAsset
    private var wallStyle: MazeWallStyle = .oak
    private var advanced = false
    private var landscape = false
    private let margin: CGFloat = 32
    private var cell: CGFloat = 100
    private var ball = SKSpriteNode()
    private var ballShadow = SKSpriteNode()
    private var smoothedInput = CGPoint.zero
    private var lastUpdate: TimeInterval?
    private var rolling = MarbleRoll()
    private var previousBallPosition = CGPoint.zero
    private var rollUniform = SKUniform(name: "u_roll", vectorFloat4: SIMD4(0, 0, 0, 1))
    private var goal = CGPoint.zero
    private var input = CGPoint.zero
    private var dragOrigin: CGPoint?
    private var touchInput: CGPoint?
    private var slopes: [MazeSlope] = []
    private var lastTime: TimeInterval = 0
    private var finished = false
    private var lastImpact: TimeInterval = 0
    private var impactCounter = MazeImpactCounter()
    private var collectibleCell: Int?
    private var collected = false
    private var tunnels: [MazeTunnel] = []
    private var gate: MazeGate?
    private var gateOpen = false
    /// One-way: rolling into the entrance sends the marble to the exit further along the route.
    private var portals: (entrance: Int, exit: Int)?
    private var shutter: MazeBoundary?
    private var shutterOpen = true
    private var fan: MazeFan?
    private var attractor: Int?
    private var breakable: MazeBoundary?
    private var breakableHits = 0
    private var lastCrack: TimeInterval = 0
    private var pits: [MazePit] = []
    private var checkpoints: [(shown: Int, source: Int)] = []
    /// Source-maze cell the marble returns to after a fall; survives rotation.
    private var respawnSource = 0
    private var bridge: MazeBridge?
    private var bridgeTime: CGFloat = 0
    private var bridgeDown = false
    private var falling = false
    private static let breakHits = 3
    private var tunnelMarker = SKShapeNode(circleOfRadius: 3)
    private var pads: [MazePad] = []
    /// Simulated height above the floor while airborne, in cells, with vertical speed.
    private var air: (z: CGFloat, vz: CGFloat, landed: Bool)?
    private var slopeHeight: CGFloat = 0
    private var slopeDownhill = CGVector.zero
    private var activeFeatureCell: Int?
    private var underground = false
    private static let airGravity: CGFloat = 9.3
    private var palette: ThemePalette { theme.palette }

    func placeCollectible(at sourceCell: Int, emoji: String) {
        collectibleCell = sourceCell
        collected = false
        drawCollectible(emoji)
    }
    private func displayed(_ direction: Direction) -> Direction {
        guard landscape else { return direction }
        switch direction {
        case .north: return .west
        case .south: return .east
        case .east: return .south
        case .west: return .north
        }
    }
    private func vector(_ direction: Direction) -> CGVector {
        switch direction {
        case .north: return CGVector(dx: 0, dy: 1)
        case .east: return CGVector(dx: 1, dy: 0)
        case .south: return CGVector(dx: 0, dy: -1)
        case .west: return CGVector(dx: -1, dy: 0)
        }
    }
    private func displayed(_ boundary: MazeBoundary) -> MazeBoundary {
        MazeBoundary(cell: displayedCell(boundary.cell), direction: displayed(boundary.direction))
    }
    /// The same edge expressed as the north or west side of a cell, as walls are drawn.
    private func canonical(_ boundary: MazeBoundary) -> MazeBoundary {
        switch boundary.direction {
        case .south: return MazeBoundary(cell: boundary.cell + maze.columns, direction: .north)
        case .east: return MazeBoundary(cell: boundary.cell + 1, direction: .west)
        default: return boundary
        }
    }
    private func displayedCell(_ sourceCell: Int) -> Int {
        landscape ? (sourceCell % sourceMaze.columns) * sourceMaze.rows + sourceCell / sourceMaze.columns : sourceCell
    }
    private func drawCollectible(_ emoji: String) {
        childNode(withName: "collectible")?.removeFromParent()
        guard !collected, let collectibleCell else { return }
        let node = SKNode(); node.name = "collectible"
        node.userData = ["emoji": emoji]
        node.position = point(displayedCell(collectibleCell)); node.zPosition = 1
        if emoji == "🍭" {
            let stick = SKShapeNode(rectOf: CGSize(width: cell * 0.035, height: cell * 0.36), cornerRadius: 1)
            stick.position.y = -cell * 0.1; stick.fillColor = .brown; stick.strokeColor = .clear; node.addChild(stick)
            for offset in [-0.11, 0.0, 0.11] {
                let puff = SKShapeNode(ellipseOf: CGSize(width: cell * 0.23, height: cell * 0.32))
                puff.position = CGPoint(x: cell * offset, y: cell * (offset == 0 ? 0.08 : 0.03))
                puff.fillColor = UIColor(red: 1, green: 0.72, blue: 0.85, alpha: 1)
                puff.strokeColor = .white; puff.lineWidth = 1; node.addChild(puff)
            }
        } else {
            let label = SKLabelNode(text: emoji); label.fontSize = cell * 0.44
            label.verticalAlignmentMode = .center; node.addChild(label)
        }
        let shadow = SKSpriteNode(texture: Self.softShadow, size: CGSize(width: cell*0.42, height: cell*0.16))
        shadow.position = CGPoint(x: cell*0.03, y: -cell*0.22); shadow.zPosition = -0.1; shadow.alpha = 0.5
        node.addChild(shadow)
        if !UIAccessibility.isReduceMotionEnabled, let art = node.children.first {
            art.run(.repeatForever(.sequence([.moveBy(x: 0, y: cell*0.035, duration: 0.9), .moveBy(x: 0, y: -cell*0.035, duration: 0.9)])))
        }
        addChild(node)
    }

    override init() {
        super.init(size: CGSize(width: 564, height: 898))
        scaleMode = .aspectFill
        backgroundColor = .clear
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTilt(_ value: CGPoint) { input = value }

    func setLandscape(_ value: Bool) {
        guard landscape != value else { return }
        let u = (ball.position.x - margin) / cell
        let v = (size.height - margin - ball.position.y) / cell
        let velocity = ball.physicsBody?.velocity ?? .zero
        let oldCell = cell, wasFinished = finished
        let savedCollected = collected, savedImpacts = impactCounter, savedGate = gateOpen
        let savedRespawn = respawnSource, savedHits = breakableHits
        let savedTime = lastTime
        let savedCell = collectibleCell
        let emoji = (childNode(withName: "collectible")?.userData?["emoji"] as? String) ?? ""
        var preservedRoll = rolling; preservedRoll.transpose()
        landscape = value
        load(sourceMaze, theme: theme, advanced: advanced, artAsset: artAsset, wallStyle: wallStyle)
        ball.position = CGPoint(x: margin + v * cell, y: size.height - margin - u * cell)
        ball.physicsBody?.velocity = CGVector(dx: -velocity.dy * cell / oldCell, dy: -velocity.dx * cell / oldCell)
        collected = savedCollected; collectibleCell = savedCell; impactCounter = savedImpacts; lastTime = savedTime
        drawCollectible(emoji)
        if savedGate { openGate(animated: false) }
        respawnSource = savedRespawn; markCheckpoints()
        for _ in 0..<savedHits { crackWall(animated: false) }
        rolling = preservedRoll; updateRollUniform()
        previousBallPosition = ball.position
        finished = wasFinished
        if wasFinished { ball.physicsBody?.isDynamic = false }
        updateShadow()
    }

    func load(_ original: Maze, theme: MazeTheme, advanced: Bool, artAsset: String? = nil, wallStyle: MazeWallStyle? = nil) {
        self.wallStyle = wallStyle ?? .random(theme: theme, seed: 0)
        self.artAsset = artAsset ?? theme.artAsset
        sourceMaze = original; self.theme = theme; self.advanced = advanced
        maze = landscape ? original.transposed() : original
        cell = 500 / CGFloat(maze.columns)
        size = CGSize(width: 564, height: CGFloat(maze.rows) * cell + 64)
        removeAllChildren(); removeAllActions()
        finished = false; lastTime = 0; lastUpdate = nil; smoothedInput = .zero; lastImpact = 0; impactCounter = MazeImpactCounter(); collectibleCell = nil; collected = false
        dragOrigin = nil; touchInput = nil; slopes = []; pads = []
        air = nil; slopeHeight = 0; slopeDownhill = .zero; activeFeatureCell = nil; underground = false
        breakableHits = 0; lastCrack = 0; respawnSource = 0; bridgeTime = 0; bridgeDown = false; falling = false; shutterOpen = true
        physicsWorld.gravity = .zero
        let features = MazeFeatures(maze: original, theme: theme, advanced: advanced)
        breakable = features.breakable.map(displayed)
        drawBoard()
        drawWalls()
        slopes = features.slopes.map { MazeSlope(cell: displayedCell($0.cell), downhill: displayed($0.downhill)) }
        slopes.forEach { addSlope($0) }
        pads = features.pads.map { MazePad(cell: displayedCell($0.cell), kind: $0.kind, direction: displayed($0.direction)) }
        pads.forEach { addPad($0) }
        tunnels = features.tunnels.map { tunnel in
            let cells = tunnel.cells.map { displayedCell($0) }
            return MazeTunnel(cells: cells, horizontal: landscape ? !tunnel.horizontal : tunnel.horizontal)
        }
        tunnels.forEach { addTunnel($0) }
        gateOpen = false
        gate = features.gate.map { MazeGate(cell: displayedCell($0.cell), direction: displayed($0.direction), lever: displayedCell($0.lever)) }
        if let gate { addGate(gate) }
        portals = features.portals.map { (displayedCell($0.0), displayedCell($0.1)) }
        if let portals { addPortal(portals.entrance, exit: false); addPortal(portals.exit, exit: true) }
        shutter = features.shutter.map(displayed)
        if let shutter { addShutter(shutter) }
        fan = features.fan.map { MazeFan(cells: $0.cells.map(displayedCell), direction: displayed($0.direction)) }
        if let fan { addFan(fan) }
        attractor = features.attractor.map(displayedCell)
        if let attractor { addAttractor(attractor) }
        if let breakable { addBreakable(breakable) }
        pits = features.pits.map { MazePit(cell: displayedCell($0.cell), side: displayed($0.side)) }
        pits.forEach { addPit($0) }
        checkpoints = features.checkpoints.map { (displayedCell($0), $0) }
        checkpoints.forEach { addCheckpoint($0.shown) }
        bridge = features.bridge.map { MazeBridge(cell: displayedCell($0.cell), retreat: displayedCell($0.retreat)) }
        if let bridge { addBridge(bridge) }
        tunnelMarker = SKShapeNode(circleOfRadius: cell * 0.06)
        tunnelMarker.fillColor = .white; tunnelMarker.strokeColor = palette.accent; tunnelMarker.lineWidth = 2
        tunnelMarker.zPosition = 13; tunnelMarker.isHidden = true; addChild(tunnelMarker)
        goal = point(maze.cells.count - 1)
        addMarkers()
        makeBall()
    }

    private func point(_ index: Int) -> CGPoint {
        CGPoint(x: margin + (CGFloat(index % maze.columns) + 0.5) * cell,
                y: size.height - margin - (CGFloat(index / maze.columns) + 0.5) * cell)
    }
    private func cellIndex(_ position: CGPoint) -> Int {
        let col = max(0, min(maze.columns - 1, Int((position.x - margin) / cell)))
        let row = max(0, min(maze.rows - 1, Int((size.height - margin - position.y) / cell)))
        return row * maze.columns + col
    }

    private func drawBoard() {
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let tone = palette
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            let frame = CGRect(x: 6, y: 4, width: size.width - 12, height: size.height - 14)
            // Tray lip and soft cast shadow under the whole toy.
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 6), blur: 14, color: Ink.primary.withAlphaComponent(0.20).cgColor)
            tone.frame.mixed(with: Ink.primary, amount: 0.16).setFill()
            UIBezierPath(roundedRect: frame.offsetBy(dx: 0, dy: 5), cornerRadius: 30).fill()
            context.restoreGState()
            // Frame top face with a gentle vertical sheen.
            context.saveGState()
            UIBezierPath(roundedRect: frame, cornerRadius: 30).addClip()
            let sheen = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [tone.frame.mixed(with: .white, amount: 0.35).cgColor, tone.frame.cgColor] as CFArray, locations: [0, 1])!
            context.drawLinearGradient(sheen, start: CGPoint(x: 0, y: frame.minY), end: CGPoint(x: 0, y: frame.maxY), options: [])
            context.restoreGState()
            UIColor.white.withAlphaComponent(0.7).setStroke()
            let rim = UIBezierPath(roundedRect: frame.insetBy(dx: 1, dy: 1), cornerRadius: 29); rim.lineWidth = 1.5; rim.stroke()
            // Recessed playing bed, just outside the outer walls.
            let inset = margin - 9
            let bed = CGRect(x: inset, y: inset - 2, width: size.width - inset*2, height: size.height - inset*2 - 4)
            let bedPath = UIBezierPath(roundedRect: bed, cornerRadius: 18)
            context.saveGState()
            bedPath.addClip()
            let floor = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [tone.floor.mixed(with: .white, amount: 0.45).cgColor, tone.floor.cgColor] as CFArray, locations: [0, 1])!
            context.drawRadialGradient(floor, startCenter: CGPoint(x: bed.midX*0.8, y: bed.minY + bed.height*0.3), startRadius: 0,
                                       endCenter: CGPoint(x: bed.midX, y: bed.midY), endRadius: max(bed.width, bed.height)*0.75, options: [.drawsAfterEndLocation])
            // Fine deterministic grain gives the surface a printed, tactile finish.
            var seed: UInt64 = 0x5eed
            for _ in 0..<Int(bed.width*bed.height/28) {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = bed.minX + CGFloat(seed >> 40 & 0xFFFF) / 65535 * bed.width
                let y = bed.minY + CGFloat(seed >> 20 & 0xFFFF) / 65535 * bed.height
                (seed & 1 == 0 ? UIColor.white.withAlphaComponent(0.35) : Ink.primary.withAlphaComponent(0.035)).setFill()
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
            // Inner shadow along the edges sells the recess.
            context.setShadow(offset: CGSize(width: 0, height: 3), blur: 6, color: Ink.primary.withAlphaComponent(0.22).cgColor)
            let ring = UIBezierPath(rect: bed.insetBy(dx: -20, dy: -20)); ring.append(bedPath); ring.usesEvenOddFillRule = true
            UIColor.black.setFill(); ring.fill()
            context.restoreGState()
        }
        let board = SKSpriteNode(texture: SKTexture(image: image), size: size)
        board.position = CGPoint(x: size.width/2, y: size.height/2); board.zPosition = -5
        addChild(board)
        // Keep level artwork separate from the reusable floor rendering. Loading a
        // level removes this node and installs that level's actual image texture.
        guard let illustration = UIImage(named: artAsset) else {
            assertionFailure("Missing level artwork: \(artAsset)")
            return
        }
        let artwork = SKSpriteNode(texture: SKTexture(image: illustration))
        artwork.name = "levelArtwork"
        artwork.userData = ["asset": artAsset]
        let side = min((size.width-18)*0.88, (size.height-22)*0.68)
        let ratio = illustration.size.width / illustration.size.height
        artwork.size = ratio >= 1 ? CGSize(width: side, height: side/ratio) : CGSize(width: side*ratio, height: side)
        artwork.position = CGPoint(x: size.width/2, y: size.height/2)
        artwork.zPosition = -4; artwork.alpha = 0.26
        addChild(artwork)
    }

    private func drawWalls() {
        // The breakable wall is drawn and simulated on its own, so it can crack and fall.
        let skippedWall = breakable.map(canonical)
        let path = CGMutablePath()
        let thickness = max(5, cell * 0.13)
        func panel(_ a: CGPoint, _ b: CGPoint) {
            path.move(to: a); path.addLine(to: b)
            let node = SKNode()
            node.position = CGPoint(x: (a.x+b.x)/2, y: (a.y+b.y)/2)
            node.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: abs(a.x-b.x)+thickness, height: abs(a.y-b.y)+thickness))
            node.physicsBody?.isDynamic = false
            node.physicsBody?.categoryBitMask = 2
            node.physicsBody?.collisionBitMask = 1
            node.physicsBody?.friction = 0.2
            addChild(node)
        }
        // Merge straight panels. One visual path gives clean, continuous rounded joins.
        for row in 0...maze.rows {
            var start: Int?
            for col in 0...maze.columns {
                let exists = col < maze.columns && (row == maze.rows || maze.hasWall(row * maze.columns + col, .north))
                    && skippedWall != MazeBoundary(cell: row * maze.columns + col, direction: .north)
                if exists && start == nil { start = col }
                if !exists, let first = start {
                    let y = size.height - margin - CGFloat(row) * cell
                    panel(CGPoint(x: margin + CGFloat(first)*cell, y: y), CGPoint(x: margin + CGFloat(col)*cell, y: y))
                    start = nil
                }
            }
        }
        for col in 0...maze.columns {
            var start: Int?
            for row in 0...maze.rows {
                let exists = row < maze.rows && (col == maze.columns || maze.hasWall(row * maze.columns + col, .west))
                    && skippedWall != MazeBoundary(cell: row * maze.columns + col, direction: .west)
                if exists && start == nil { start = row }
                if !exists, let first = start {
                    let x = margin + CGFloat(col)*cell
                    panel(CGPoint(x: x, y: size.height-margin-CGFloat(first)*cell), CGPoint(x: x, y: size.height-margin-CGFloat(row)*cell))
                    start = nil
                }
            }
        }
        drawWallMaterial(path: path, thickness: thickness)
    }

    /// Walls render once into a single texture: cast shadow, side face, top face,
    /// material and bevel. One sprite replaces several full-board shape strokes.
    private func drawWallMaterial(path: CGPath, thickness: CGFloat) {
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let top = wallStyle.color
        let depth = max(2.5, thickness*0.5)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            // Maze paths use SpriteKit's lower-left origin; UIKit images use upper-left.
            ctx.translateBy(x: 0, y: size.height); ctx.scaleBy(x: 1, y: -1)
            ctx.setLineCap(.round); ctx.setLineJoin(.round)
            func stroke(_ color: UIColor, width: CGFloat, dy: CGFloat) {
                ctx.saveGState(); ctx.translateBy(x: 0, y: dy)
                ctx.addPath(path); ctx.setLineWidth(width); ctx.setStrokeColor(color.cgColor); ctx.strokePath()
                ctx.restoreGState()
            }
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 1, height: 4), blur: 5, color: Ink.primary.withAlphaComponent(0.28).cgColor)
            stroke(top.mixed(with: Ink.primary, amount: 0.32), width: thickness, dy: -depth)
            ctx.restoreGState()
            stroke(top.mixed(with: Ink.primary, amount: 0.22), width: thickness, dy: -depth*0.5)
            stroke(top, width: thickness, dy: 0)
            ctx.saveGState()
            ctx.addPath(path.copy(strokingWithWidth: thickness, lineCap: .round, lineJoin: .round, miterLimit: 1))
            ctx.clip()
            ctx.saveGState(); ctx.setAlpha(0.55)
            self.drawPattern(ctx, thickness*0.86)
            ctx.restoreGState()
            // Bevel: rim light on the upper edge, soft shade on the lower edge.
            stroke(UIColor.white.withAlphaComponent(0.45), width: thickness*0.35, dy: thickness*0.42)
            stroke(Ink.primary.withAlphaComponent(0.10), width: thickness*0.4, dy: -thickness*0.45)
            ctx.restoreGState()
        }
        let material = SKSpriteNode(texture: SKTexture(image: image), size: size)
        material.userData = ["style": wallStyle.rawValue]
        material.name = "wallMaterial"; material.position = CGPoint(x: size.width/2, y: size.height/2)
        material.zPosition = 3; addChild(material)
    }

    private func drawPattern(_ ctx: CGContext, _ t: CGFloat) {
            let ink = Ink.primary
            switch wallStyle {
            case .carrot:
                ctx.setFillColor(UIColor(red: 1, green: 0.63, blue: 0.23, alpha: 1).cgColor)
                ctx.setStrokeColor(UIColor(red: 0.32, green: 0.58, blue: 0.28, alpha: 0.95).cgColor)
                ctx.setLineWidth(t*0.22)
                for y in stride(from: t*0.2, through: size.height, by: t*1.8) {
                    for x in stride(from: t*0.2, through: size.width, by: t*1.8) {
                        ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x+t*0.7, y: y))
                        ctx.addLine(to: CGPoint(x: x+t*0.35, y: y-t)); ctx.closePath(); ctx.fillPath()
                        ctx.move(to: CGPoint(x: x+t*0.35, y: y)); ctx.addLine(to: CGPoint(x: x+t*0.18, y: y+t*0.45)); ctx.strokePath()
                    }
                }
            case .mushroom:
                ctx.setFillColor(UIColor(red: 0.87, green: 0.39, blue: 0.29, alpha: 0.9).cgColor)
                for y in stride(from: t*0.1, through: size.height, by: t*1.6) {
                    for x in stride(from: t*0.1, through: size.width, by: t*1.7) {
                        ctx.fillEllipse(in: CGRect(x: x, y: y, width: t*1.5, height: t*1.25))
                    }
                }
                ctx.setFillColor(UIColor(red: 1, green: 0.96, blue: 0.81, alpha: 1).cgColor)
                for y in stride(from: t*0.3, through: size.height, by: t*1.6) {
                    for x in stride(from: t*0.4, through: size.width, by: t*1.7) {
                        ctx.fillEllipse(in: CGRect(x: x, y: y, width: t*0.30, height: t*0.30))
                        ctx.fillEllipse(in: CGRect(x: x+t*0.65, y: y+t*0.42, width: t*0.22, height: t*0.22))
                    }
                }
            case .shell:
                ctx.setStrokeColor(UIColor(red: 0.88, green: 0.57, blue: 0.51, alpha: 0.9).cgColor)
                ctx.setLineWidth(t*0.10)
                for y in stride(from: t, through: size.height, by: t*1.8) {
                    for x in stride(from: t, through: size.width, by: t*2.2) {
                        ctx.addArc(center: CGPoint(x: x, y: y), radius: t*0.85, startAngle: 0, endAngle: .pi, clockwise: false); ctx.strokePath()
                        for i in 1...4 {
                            let angle = CGFloat(i)*CGFloat.pi/5
                            ctx.move(to: CGPoint(x: x, y: y))
                            ctx.addLine(to: CGPoint(x: x+cos(angle)*t*0.85, y: y+sin(angle)*t*0.85)); ctx.strokePath()
                        }
                    }
                }
            case .castle:
                // Rectangular stone blocks and gold mortar contrast with cloud pillows.
                ctx.setStrokeColor(UIColor(red: 0.78, green: 0.59, blue: 0.3, alpha: 0.8).cgColor)
                ctx.setLineWidth(t*0.12)
                for row in 0...Int(size.height/t) {
                    let y = CGFloat(row)*t
                    ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: size.width, y: y)); ctx.strokePath()
                    for x in stride(from: CGFloat(row%2)*t, through: size.width, by: t*2) {
                        ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x, y: y+t)); ctx.strokePath()
                    }
                }
            case .galaxy:
                ctx.setFillColor(UIColor(red: 1, green: 0.85, blue: 0.42, alpha: 0.95).cgColor)
                for y in stride(from: t*0.5, through: size.height, by: t*1.7) {
                    for x in stride(from: t*0.5, through: size.width, by: t*2.3) {
                        ctx.saveGState(); ctx.translateBy(x: x, y: y)
                        ctx.addPath(Self.starPath(radius: t*0.38)); ctx.fillPath(); ctx.restoreGState()
                    }
                }
                ctx.setStrokeColor(UIColor(red: 0.78, green: 0.7, blue: 1, alpha: 0.65).cgColor)
                ctx.setLineWidth(t*0.1)
                for y in stride(from: CGFloat(0), through: size.height, by: t*3) {
                    ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: size.width, y: y+size.width*0.4)); ctx.strokePath()
                }

            case .oak:
                // Fine oak grain and elongated knots in a wooden toy fence.
                ctx.setStrokeColor(ink.withAlphaComponent(0.18).cgColor)
                ctx.setLineWidth(max(0.6, t*0.075))
                for y in stride(from: CGFloat(0), through: size.height, by: t*0.34) {
                    ctx.move(to: CGPoint(x: 0, y: y))
                    ctx.addCurve(to: CGPoint(x: size.width, y: y+t*0.12), control1: CGPoint(x: size.width*0.3, y: y+t*0.3), control2: CGPoint(x: size.width*0.7, y: y-t*0.3))
                    ctx.strokePath()
                }
                for y in stride(from: t, through: size.height, by: t*4) {
                    for x in stride(from: t, through: size.width, by: t*6) {
                        ctx.strokeEllipse(in: CGRect(x: x, y: y, width: t*1.8, height: t*0.38))
                    }
                }
            case .marshmallow:
                // Big pillowy sugar blocks with soft seams, rather than candy stripes.
                ctx.setFillColor(UIColor(red: 1, green: 0.97, blue: 0.98, alpha: 0.9).cgColor)
                ctx.setStrokeColor(UIColor(red: 0.84, green: 0.53, blue: 0.7, alpha: 0.45).cgColor)
                ctx.setLineWidth(t*0.10)
                for y in stride(from: CGFloat(0), through: size.height, by: t*1.2) {
                    for x in stride(from: CGFloat(0), through: size.width, by: t*2.1) {
                        let block = CGPath(roundedRect: CGRect(x: x, y: y, width: t*1.95, height: t*1.07), cornerWidth: t*0.45, cornerHeight: t*0.45, transform: nil)
                        ctx.addPath(block); ctx.drawPath(using: .fillStroke)
                    }
                }
            case .pudding:
                // Custard with thick caramel drips: distinct shape, spacing and palette.
                ctx.setFillColor(UIColor(red: 0.68, green: 0.32, blue: 0.12, alpha: 0.8).cgColor)
                for y in stride(from: CGFloat(0), through: size.height, by: t*2.5) {
                    ctx.fill(CGRect(x: 0, y: y, width: size.width, height: t*0.23))
                    for x in stride(from: t*0.2, through: size.width, by: t*1.8) {
                        ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: t*0.48, height: t*0.93), cornerWidth: t*0.24, cornerHeight: t*0.24, transform: nil)); ctx.fillPath()
                    }
                }
                ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.55).cgColor); ctx.setLineWidth(t*0.12)
                for x in stride(from: t, through: size.width, by: t*2.5) {
                    ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: size.height)); ctx.strokePath()
                }
            case .vine:
                // Winding vines and paired leaves, entirely inside the hedge.
                ctx.setStrokeColor(UIColor(red: 0.77, green: 0.88, blue: 0.48, alpha: 0.7).cgColor)
                ctx.setFillColor(UIColor(red: 0.77, green: 0.88, blue: 0.48, alpha: 0.65).cgColor)
                ctx.setLineWidth(t*0.12)
                for y in stride(from: t, through: size.height, by: t*1.8) {
                    for x in stride(from: t, through: size.width, by: t*2.4) {
                        ctx.move(to: CGPoint(x: x, y: y)); ctx.addQuadCurve(to: CGPoint(x: x+t*2.4, y: y), control: CGPoint(x: x+t*1.2, y: y+t*0.65)); ctx.strokePath()
                        ctx.fillEllipse(in: CGRect(x: x+t*0.3, y: y, width: t*0.75, height: t*0.32))
                        ctx.fillEllipse(in: CGRect(x: x+t*1.3, y: y+t*0.2, width: t*0.65, height: t*0.32))
                    }
                }
            case .coral:
                // Rounded coral ridges, with small pale pores in the wall surface.
                ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.42).cgColor); ctx.setLineWidth(t*0.13)
                for y in stride(from: t, through: size.height, by: t*1.5) {
                    for x in stride(from: t, through: size.width, by: t*1.6) {
                        ctx.addArc(center: CGPoint(x: x, y: y), radius: t*0.55, startAngle: 0, endAngle: .pi, clockwise: false); ctx.strokePath()
                        ctx.setFillColor(UIColor.white.withAlphaComponent(0.35).cgColor)
                        ctx.fillEllipse(in: CGRect(x: x+t*0.5, y: y+t*0.4, width: t*0.18, height: t*0.18))
                    }
                }
            case .cloud:
                // Overlapping ivory pillows give the wall a soft cloud material.
                ctx.setFillColor(UIColor.white.withAlphaComponent(0.65).cgColor)
                ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.9).cgColor); ctx.setLineWidth(t*0.08)
                for y in stride(from: t, through: size.height, by: t*1.1) {
                    for x in stride(from: t, through: size.width, by: t*1.9) {
                        let rect = CGRect(x: x, y: y, width: t*1.7, height: t*0.85)
                        ctx.fillEllipse(in: rect); ctx.strokeEllipse(in: rect)
                    }
                }
            case .lunar:
                // Toy spacecraft panels, recessed seams and short mint light strips.
                ctx.setStrokeColor(ink.withAlphaComponent(0.35).cgColor); ctx.setLineWidth(t*0.13)
                for x in stride(from: t, through: size.width, by: t*3) {
                    ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: size.height)); ctx.strokePath()
                }
                for y in stride(from: t, through: size.height, by: t*3) {
                    ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: size.width, y: y)); ctx.strokePath()
                    for x in stride(from: t*0.4, through: size.width, by: t*3) {
                        ctx.setFillColor(UIColor(red: 0.65, green: 1, blue: 0.89, alpha: 0.85).cgColor)
                        ctx.fill(CGRect(x: x, y: y+t*0.4, width: t*0.65, height: t*0.16))
                    }
                }
            }
    }

    private func makeBall() {
        ballShadow = SKSpriteNode(texture: Self.softShadow, size: CGSize(width: cell*0.58, height: cell*0.42))
        ballShadow.alpha = 0.55; ballShadow.zPosition = 8; addChild(ballShadow)
        let diameter = cell * 0.48
        ball = SKSpriteNode(texture: marbleTexture(), size: CGSize(width: diameter, height: diameter))
        ball.name = "ball"; ball.position = point(0); ball.zPosition = 10
        rolling = MarbleRoll(); previousBallPosition = ball.position
        rollUniform = SKUniform(name: "u_roll", vectorFloat4: SIMD4(0, 0, 0, 1))
        ball.shader = SKShader(source: Self.rollingShader, uniforms: [rollUniform])
        let body = SKPhysicsBody(circleOfRadius: diameter * 0.405)
        body.restitution = 0.20; body.friction = 0.22
        body.linearDamping = 0.95; body.allowsRotation = false
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = 1; body.collisionBitMask = 2; body.contactTestBitMask = 2 | 4
        ball.physicsBody = body; addChild(ball); updateShadow()
    }
    private func updateShadow() {
        // Key light is upper-left, so the contact shadow falls lower-right. Height pushes
        // it further away and softens it; on a slope it also slides toward the downhill side.
        let z = air?.z ?? 0
        let lift = z + slopeHeight * 0.16
        ballShadow.position = CGPoint(x: ball.position.x + cell*(0.05 + lift*0.55) + slopeDownhill.dx*slopeHeight*cell*0.10,
                                      y: ball.position.y - cell*(0.08 + lift*0.70) + slopeDownhill.dy*slopeHeight*cell*0.10)
        ballShadow.alpha = 0.55 * max(0.25, 1 - z*1.4)
        ballShadow.size = CGSize(width: cell*0.58*(1 + z*0.5), height: cell*0.42*(1 + z*0.5))
        guard !finished else { return }
        let diameter = cell * 0.48 * (1 + z*0.85 + slopeHeight*0.09)
        // Sprite size only: the physics body keeps its radius, so clearance never changes.
        ball.size = CGSize(width: diameter, height: diameter)
        ball.zPosition = air == nil ? 10 : 14
    }

    private func addMarkers() {
        let start = SKShapeNode(circleOfRadius: cell*0.27)
        start.position = point(0); start.zPosition = 0
        start.strokeColor = palette.accent.withAlphaComponent(0.35); start.lineWidth = 1.5
        start.fillColor = palette.accent.withAlphaComponent(0.08); addChild(start)
        // Goal: a recessed cup with a gold rim, and a star that sits in it.
        let cup = SKSpriteNode(texture: Self.goalCup, size: CGSize(width: cell*0.74, height: cell*0.74))
        cup.position = goal; cup.zPosition = 0.3; addChild(cup)
        let halo = SKShapeNode(circleOfRadius: cell*0.33)
        halo.position = goal; halo.zPosition = 0.4
        halo.fillColor = .clear
        halo.strokeColor = Ink.gold.withAlphaComponent(0.55)
        halo.name = "goalHalo"
        halo.physicsBody = SKPhysicsBody(circleOfRadius: cell*0.33)
        halo.physicsBody?.isDynamic = false
        halo.physicsBody?.categoryBitMask = 4
        halo.physicsBody?.collisionBitMask = 0
        halo.physicsBody?.contactTestBitMask = 1
        halo.lineWidth = 1.5; addChild(halo)
        let glow = SKSpriteNode(texture: Self.glow, size: CGSize(width: cell*0.9, height: cell*0.9))
        glow.position = goal; glow.zPosition = 0.45; glow.alpha = 0.55
        addChild(glow)
        let shadow = SKShapeNode(path: Self.starPath(radius: cell*0.2))
        shadow.fillColor = Ink.goldDeep
        shadow.strokeColor = .clear; shadow.position = CGPoint(x: goal.x, y: goal.y-2); shadow.zPosition = 0.5; addChild(shadow)
        let star = SKShapeNode(path: Self.starPath(radius: cell*0.2))
        star.name = "goalStar"; star.position = goal; star.zPosition = 0.6
        star.fillColor = Ink.gold
        star.strokeColor = Ink.goldLight; star.lineWidth = 1.2; addChild(star)
        if !UIAccessibility.isReduceMotionEnabled {
            star.run(.repeatForever(.sequence([.scale(to: 1.06, duration: 1.1), .scale(to: 1, duration: 1.1)])))
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.85, duration: 1.1), .fadeAlpha(to: 0.45, duration: 1.1)])))
        }
    }

    private func addSlope(_ slope: MazeSlope) {
        let track = SKNode(); track.name = "slope"; track.position = point(slope.cell); track.zPosition = 0.1
        switch slope.downhill {
        case .north: track.zRotation = 0
        case .east: track.zRotation = -.pi/2
        case .south: track.zRotation = .pi
        case .west: track.zRotation = .pi/2
        }
        let bed = SKShapeNode(rectOf: CGSize(width: cell*0.65, height: cell*0.80), cornerRadius: cell*0.10)
        bed.fillColor = palette.accent.withAlphaComponent(0.25)
        bed.strokeColor = palette.accent.withAlphaComponent(0.55); bed.lineWidth = 1
        track.addChild(bed)
        // Uphill half catches the light, downhill half falls into shade: reads as a ramp.
        for (sign, color) in [(CGFloat(1), UIColor.white.withAlphaComponent(0.28)), (CGFloat(-1), Ink.primary.withAlphaComponent(0.12))] {
            let half = SKShapeNode(rectOf: CGSize(width: cell*0.65, height: cell*0.40), cornerRadius: cell*0.08)
            half.position.y = -sign*cell*0.20; half.fillColor = color; half.strokeColor = .clear
            track.addChild(half)
        }
        // Tapering bands and chevrons point downhill. No collision bodies obstruct the corridor.
        for i in 0..<4 {
            let stripe = SKShapeNode(rectOf: CGSize(width: cell*CGFloat(0.54-Double(i)*0.055), height: cell*0.035), cornerRadius: 1)
            stripe.position.y = cell*CGFloat(-0.30+Double(i)*0.17)
            stripe.fillColor = palette.accent.withAlphaComponent(CGFloat(0.28-Double(i)*0.045))
            stripe.strokeColor = .clear; track.addChild(stripe)
        }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -cell*0.13, y: -cell*0.03))
        path.addLine(to: CGPoint(x: 0, y: cell*0.10))
        path.addLine(to: CGPoint(x: cell*0.13, y: -cell*0.03))
        let arrow = SKShapeNode(path: path); arrow.lineWidth = max(2, cell*0.045)
        arrow.lineCap = .round; arrow.lineJoin = .round
        arrow.strokeColor = palette.accent.withAlphaComponent(0.75); track.addChild(arrow)
        addChild(track)
    }

    private func addPad(_ pad: MazePad) {
        let node = SKNode(); node.name = "pad\(pad.cell)"; node.position = point(pad.cell); node.zPosition = 0.2
        switch pad.direction {
        case .north: node.zRotation = 0
        case .east: node.zRotation = -.pi/2
        case .south: node.zRotation = .pi
        case .west: node.zRotation = .pi/2
        }
        func chevron(_ y: CGFloat, _ color: UIColor, _ width: CGFloat) -> SKShapeNode {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -cell*0.14, y: y-cell*0.07)); path.addLine(to: CGPoint(x: 0, y: y+cell*0.06))
            path.addLine(to: CGPoint(x: cell*0.14, y: y-cell*0.07))
            let shape = SKShapeNode(path: path); shape.lineWidth = width; shape.lineCap = .round; shape.lineJoin = .round
            shape.strokeColor = color; return shape
        }
        let animate = !UIAccessibility.isReduceMotionEnabled
        switch pad.kind {
        case .spring:
            // Coil seen from above: concentric rings under a bright pad top.
            let base = SKShapeNode(circleOfRadius: cell*0.30)
            base.fillColor = Ink.primary.withAlphaComponent(0.18); base.strokeColor = .clear; base.position = CGPoint(x: cell*0.02, y: -cell*0.03)
            node.addChild(base)
            for r in [0.27, 0.21, 0.15] {
                let ring = SKShapeNode(circleOfRadius: cell*CGFloat(r))
                ring.strokeColor = UIColor(white: 0.55, alpha: 0.9); ring.lineWidth = max(1.5, cell*0.025); ring.fillColor = .clear
                node.addChild(ring)
            }
            let top = SKShapeNode(circleOfRadius: cell*0.12)
            top.fillColor = UIColor(red: 1, green: 0.42, blue: 0.38, alpha: 1); top.strokeColor = .white; top.lineWidth = 1.5
            node.addChild(top)
            node.addChild(chevron(cell*0.02, .white, max(2, cell*0.035)))
        case .boost:
            let bed = SKShapeNode(rectOf: CGSize(width: cell*0.62, height: cell*0.78), cornerRadius: cell*0.12)
            bed.fillColor = UIColor(red: 1, green: 0.78, blue: 0.2, alpha: 0.35); bed.strokeColor = UIColor(red: 1, green: 0.62, blue: 0.1, alpha: 0.8)
            bed.lineWidth = 1.5; node.addChild(bed)
            for (i, y) in [-0.2, 0.0, 0.2].enumerated() {
                let c = chevron(cell*CGFloat(y), UIColor(red: 1, green: 0.55, blue: 0.05, alpha: 0.9), max(2.5, cell*0.05))
                node.addChild(c)
                if animate { c.run(.repeatForever(.sequence([.wait(forDuration: Double(i)*0.12), .fadeAlpha(to: 0.3, duration: 0.18), .fadeAlpha(to: 1, duration: 0.18), .wait(forDuration: 0.36-Double(i)*0.12)]))) }
            }
        case .current:
            let bed = SKShapeNode(rectOf: CGSize(width: cell*0.66, height: cell*0.86), cornerRadius: cell*0.14)
            bed.fillColor = UIColor(red: 0.3, green: 0.7, blue: 0.95, alpha: 0.28); bed.strokeColor = .clear
            node.addChild(bed)
            for x in [-0.16, 0.0, 0.16] {
                let wave = CGMutablePath()
                wave.move(to: CGPoint(x: cell*CGFloat(x), y: -cell*0.30))
                wave.addCurve(to: CGPoint(x: cell*CGFloat(x), y: cell*0.30), control1: CGPoint(x: cell*CGFloat(x+0.07), y: -cell*0.1), control2: CGPoint(x: cell*CGFloat(x-0.07), y: cell*0.1))
                let line = SKShapeNode(path: wave); line.strokeColor = UIColor.white.withAlphaComponent(0.6); line.lineWidth = max(1.5, cell*0.025)
                node.addChild(line)
            }
            let arrow = chevron(cell*0.16, UIColor.white.withAlphaComponent(0.9), max(2, cell*0.04))
            node.addChild(arrow)
            if animate { arrow.run(.repeatForever(.sequence([.moveBy(x: 0, y: cell*0.10, duration: 0.6), .fadeOut(withDuration: 0.1), .moveBy(x: 0, y: -cell*0.10, duration: 0), .fadeIn(withDuration: 0.1)]))) }
        case .ice:
            let bed = SKShapeNode(rectOf: CGSize(width: cell*0.80, height: cell*0.80), cornerRadius: cell*0.16)
            bed.fillColor = UIColor(red: 0.82, green: 0.95, blue: 1, alpha: 0.75); bed.strokeColor = UIColor.white; bed.lineWidth = 1.5
            node.addChild(bed)
            for (x, y, w) in [(-0.18, 0.16, 0.22), (0.12, -0.12, 0.30), (0.2, 0.22, 0.12)] {
                let glint = SKShapeNode(rectOf: CGSize(width: cell*CGFloat(w), height: cell*0.03), cornerRadius: 1)
                glint.position = CGPoint(x: cell*CGFloat(x), y: cell*CGFloat(y)); glint.zRotation = .pi/4
                glint.fillColor = .white; glint.strokeColor = .clear; node.addChild(glint)
            }
        case .mud:
            let bed = SKShapeNode(ellipseOf: CGSize(width: cell*0.80, height: cell*0.74))
            bed.fillColor = UIColor(red: 0.47, green: 0.32, blue: 0.2, alpha: 0.62); bed.strokeColor = .clear
            node.addChild(bed)
            for (x, y, r) in [(-0.16, 0.1, 0.07), (0.14, -0.08, 0.09), (0.05, 0.2, 0.05)] {
                let bubble = SKShapeNode(circleOfRadius: cell*CGFloat(r))
                bubble.position = CGPoint(x: cell*CGFloat(x), y: cell*CGFloat(y))
                bubble.fillColor = UIColor(red: 0.6, green: 0.44, blue: 0.3, alpha: 0.8); bubble.strokeColor = .clear
                node.addChild(bubble)
            }
        }
        addChild(node)
    }

    private func tunnelFrame(_ tunnel: MazeTunnel) -> (center: CGPoint, length: CGFloat) {
        let a = point(tunnel.cells.first!), b = point(tunnel.cells.last!)
        return (CGPoint(x: (a.x+b.x)/2, y: (a.y+b.y)/2), hypot(a.x-b.x, a.y-b.y))
    }
    private func addTunnel(_ tunnel: MazeTunnel) {
        let frame = tunnelFrame(tunnel)
        let roof = SKNode(); roof.position = frame.center; roof.zPosition = 12
        if tunnel.horizontal { roof.zRotation = .pi / 2 }
        let length = frame.length + cell * 0.58
        // Soft shadow under the roof sells that it stands above the floor.
        let shade = SKShapeNode(rectOf: CGSize(width: cell * 0.80, height: length), cornerRadius: cell * 0.12)
        shade.position = CGPoint(x: cell * 0.04, y: -cell * 0.05); shade.fillColor = Ink.primary.withAlphaComponent(0.22)
        shade.strokeColor = .clear; shade.zPosition = -0.1; roof.addChild(shade)
        let cover = SKShapeNode(rectOf: CGSize(width: cell * 0.78, height: length), cornerRadius: cell * 0.12)
        cover.fillColor = palette.accent; cover.strokeColor = palette.accentDeep; cover.lineWidth = 2
        roof.addChild(cover)
        for sign: CGFloat in [-1, 1] {
            let mouth = SKShapeNode(rectOf: CGSize(width: cell * 0.62, height: cell * 0.09), cornerRadius: cell * 0.04)
            mouth.position.y = sign * (length/2 - cell * 0.01)
            mouth.fillColor = Ink.primary.withAlphaComponent(0.55); mouth.strokeColor = .clear; roof.addChild(mouth)
        }
        for offset in stride(from: -length/2 + cell*0.19, through: length/2 - cell*0.19, by: cell*0.2) {
            let rib = SKShapeNode(rectOf: CGSize(width: cell * 0.66, height: cell * 0.035), cornerRadius: cell * 0.015)
            rib.position.y = offset; rib.fillColor = UIColor.white.withAlphaComponent(0.35); rib.strokeColor = .clear
            roof.addChild(rib)
        }
        addChild(roof)
    }

    private func gateBoundary(_ gate: MazeGate) -> (position: CGPoint, vertical: Bool) {
        let c = point(gate.cell), d = vector(gate.direction)
        return (CGPoint(x: c.x + d.dx*cell/2, y: c.y + d.dy*cell/2), d.dx != 0)
    }
    private func addGate(_ gate: MazeGate) {
        let boundary = gateBoundary(gate)
        let thickness = max(5, cell * 0.13)
        let bars = SKNode(); bars.name = "gate"; bars.position = boundary.position; bars.zPosition = 4
        if boundary.vertical { bars.zRotation = .pi/2 }
        let lockColor = UIColor(red: 0.95, green: 0.42, blue: 0.36, alpha: 1)
        for x in stride(from: -cell*0.36, through: cell*0.36, by: cell*0.18) {
            let post = SKShapeNode(rectOf: CGSize(width: thickness*0.5, height: thickness*1.6), cornerRadius: thickness*0.2)
            post.position.x = x; post.fillColor = lockColor; post.strokeColor = lockColor.mixed(with: Ink.primary, amount: 0.3)
            bars.addChild(post)
        }
        let rail = SKShapeNode(rectOf: CGSize(width: cell*0.86, height: thickness*0.45), cornerRadius: thickness*0.2)
        rail.fillColor = lockColor.mixed(with: .white, amount: 0.25); rail.strokeColor = .clear; bars.addChild(rail)
        bars.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: cell, height: thickness))
        bars.physicsBody?.isDynamic = false; bars.physicsBody?.categoryBitMask = 2
        bars.physicsBody?.collisionBitMask = 1; bars.physicsBody?.friction = 0.2
        addChild(bars)
        // Floor switch with a matching colour, so the link between them reads at a glance.
        let lever = SKNode(); lever.name = "lever"; lever.position = point(gate.lever); lever.zPosition = 0.2
        let plate = SKShapeNode(circleOfRadius: cell*0.26)
        plate.fillColor = Ink.primary.withAlphaComponent(0.15); plate.strokeColor = lockColor; plate.lineWidth = 2
        lever.addChild(plate)
        let button = SKShapeNode(circleOfRadius: cell*0.15)
        button.name = "button"; button.fillColor = lockColor; button.strokeColor = .white; button.lineWidth = 1.5
        lever.addChild(button)
        let key = SKLabelNode(text: "🔑"); key.fontSize = cell*0.18; key.verticalAlignmentMode = .center
        lever.addChild(key)
        if !UIAccessibility.isReduceMotionEnabled {
            plate.run(.repeatForever(.sequence([.fadeAlpha(to: 0.4, duration: 0.7), .fadeAlpha(to: 1, duration: 0.7)])))
        }
        addChild(lever)
    }
    private func openGate(animated: Bool) {
        guard !gateOpen else { return }
        gateOpen = true
        guard let bars = childNode(withName: "gate") else { return }
        bars.physicsBody = nil
        let button = childNode(withName: "lever")?.childNode(withName: "button") as? SKShapeNode
        button?.fillColor = UIColor(red: 0.45, green: 0.8, blue: 0.45, alpha: 1)
        if animated && !UIAccessibility.isReduceMotionEnabled {
            // Bars sink into the floor rather than vanish.
            bars.run(.sequence([.group([.scaleY(to: 0.1, duration: 0.35), .fadeAlpha(to: 0.25, duration: 0.35)])]))
            button?.run(.sequence([.scale(to: 0.7, duration: 0.08), .scale(to: 0.85, duration: 0.1)]))
        } else {
            bars.yScale = 0.1; bars.alpha = 0.25; button?.setScale(0.85)
        }
    }

    private func boundaryNode(_ boundary: MazeBoundary, name: String, color: UIColor) -> SKNode {
        let c = point(boundary.cell), d = vector(boundary.direction)
        let thickness = max(5, cell * 0.13)
        let node = SKNode(); node.name = name; node.zPosition = 4
        node.position = CGPoint(x: c.x + d.dx*cell/2, y: c.y + d.dy*cell/2)
        if d.dx != 0 { node.zRotation = .pi/2 }
        for x in stride(from: -cell*0.36, through: cell*0.36, by: cell*0.18) {
            let post = SKShapeNode(rectOf: CGSize(width: thickness*0.5, height: thickness*1.6), cornerRadius: thickness*0.2)
            post.position.x = x; post.fillColor = color; post.strokeColor = color.mixed(with: Ink.primary, amount: 0.3)
            node.addChild(post)
        }
        let rail = SKShapeNode(rectOf: CGSize(width: cell*0.86, height: thickness*0.45), cornerRadius: thickness*0.2)
        rail.fillColor = color.mixed(with: .white, amount: 0.25); rail.strokeColor = .clear; node.addChild(rail)
        return node
    }
    private func setBarrier(_ node: SKNode, solid: Bool) {
        let thickness = max(5, cell * 0.13)
        if solid {
            node.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: cell, height: thickness))
            node.physicsBody?.isDynamic = false; node.physicsBody?.categoryBitMask = 2
            node.physicsBody?.collisionBitMask = 1; node.physicsBody?.friction = 0.2
        } else { node.physicsBody = nil }
    }
    /// Farm fence that rises and sinks on a fixed rhythm; the marble has to time its run.
    private func addShutter(_ boundary: MazeBoundary) {
        let node = boundaryNode(boundary, name: "shutter", color: UIColor(red: 0.62, green: 0.43, blue: 0.25, alpha: 1))
        node.yScale = 0.1; node.alpha = 0.3
        addChild(node)
    }
    private func updateShutter() {
        guard let shutter, let node = childNode(withName: "shutter") else { return }
        let phase = lastTime.truncatingRemainder(dividingBy: 3.6)
        var wantOpen = phase < 2.0
        // Never close onto the marble.
        let c = point(shutter.cell), d = vector(shutter.direction)
        let edge = CGPoint(x: c.x + d.dx*cell/2, y: c.y + d.dy*cell/2)
        if !wantOpen && hypot(ball.position.x-edge.x, ball.position.y-edge.y) < cell*0.42 { wantOpen = true }
        // Warn shortly before closing.
        let warning = wantOpen && phase > 1.55
        node.alpha = shutterOpen ? (warning ? 0.65 : 0.3) : 1
        guard wantOpen != shutterOpen else { return }
        shutterOpen = wantOpen
        setBarrier(node, solid: !wantOpen)
        node.removeAllActions()
        node.run(.group([.scaleY(to: wantOpen ? 0.1 : 1, duration: 0.18), .fadeAlpha(to: wantOpen ? 0.3 : 1, duration: 0.18)]))
    }

    private func addFan(_ fan: MazeFan) {
        let d = vector(fan.direction)
        // The fan housing stands at the upwind end; streaks travel downwind over both cells.
        let upwind = point(fan.cells.first { c in !fan.cells.contains(where: { point($0).x*d.dx + point($0).y*d.dy < point(c).x*d.dx + point(c).y*d.dy }) } ?? fan.cells[0])
        let a = point(fan.cells[0]), b = point(fan.cells[1])
        let area = SKNode(); area.position = CGPoint(x: (a.x+b.x)/2, y: (a.y+b.y)/2); area.zPosition = 0.2
        area.zRotation = atan2(d.dy, d.dx) - .pi/2
        let bed = SKShapeNode(rectOf: CGSize(width: cell*0.62, height: cell*1.8), cornerRadius: cell*0.14)
        bed.fillColor = UIColor(red: 0.78, green: 0.9, blue: 1, alpha: 0.35); bed.strokeColor = .clear; area.addChild(bed)
        let animate = !UIAccessibility.isReduceMotionEnabled
        for (i, x) in [-0.16, 0.0, 0.16].enumerated() {
            let streak = SKShapeNode(rectOf: CGSize(width: cell*0.03, height: cell*0.22), cornerRadius: cell*0.015)
            streak.fillColor = .white; streak.strokeColor = .clear; streak.alpha = 0.8
            streak.position = CGPoint(x: cell*CGFloat(x), y: -cell*0.7 + CGFloat(i)*cell*0.3)
            area.addChild(streak)
            if animate {
                streak.run(.repeatForever(.sequence([.moveTo(y: cell*0.75, duration: 0.9 - Double(i)*0.2), .moveTo(y: -cell*0.75, duration: 0)])))
            }
        }
        addChild(area)
        let housing = SKNode(); housing.position = CGPoint(x: upwind.x - d.dx*cell*0.30, y: upwind.y - d.dy*cell*0.30); housing.zPosition = 6
        let ring = SKShapeNode(circleOfRadius: cell*0.17); ring.fillColor = UIColor(white: 0.95, alpha: 1)
        ring.strokeColor = UIColor(white: 0.6, alpha: 1); ring.lineWidth = 2; housing.addChild(ring)
        let blades = SKNode()
        for k in 0..<3 {
            let blade = SKShapeNode(ellipseOf: CGSize(width: cell*0.08, height: cell*0.24))
            blade.position = CGPoint(x: cos(CGFloat(k)*2.09)*cell*0.07, y: sin(CGFloat(k)*2.09)*cell*0.07)
            blade.zRotation = CGFloat(k)*2.09 - .pi/2
            blade.fillColor = UIColor(red: 0.5, green: 0.72, blue: 0.95, alpha: 1); blade.strokeColor = .clear; blades.addChild(blade)
        }
        housing.addChild(blades)
        if animate { blades.run(.repeatForever(.rotate(byAngle: -.pi*2, duration: 0.5))) }
        addChild(housing)
    }

    /// Whirlpool or black hole at the end of a dead-end branch beside the route.
    private func addAttractor(_ index: Int) {
        let node = SKNode(); node.position = point(index); node.zPosition = 0.25
        let deep = theme == .space ? UIColor(red: 0.12, green: 0.08, blue: 0.25, alpha: 1) : UIColor(red: 0.1, green: 0.35, blue: 0.6, alpha: 1)
        for (i, r) in [0.36, 0.27, 0.18, 0.09].enumerated() {
            let disc = SKShapeNode(circleOfRadius: cell*CGFloat(r))
            disc.fillColor = deep.withAlphaComponent(0.15 + CGFloat(i)*0.2); disc.strokeColor = .clear; node.addChild(disc)
        }
        let swirl = SKNode()
        for k in 0..<4 {
            let arc = CGMutablePath()
            arc.addArc(center: .zero, radius: cell*0.28, startAngle: CGFloat(k)*(.pi/2), endAngle: CGFloat(k)*(.pi/2) + 1.0, clockwise: false)
            let line = SKShapeNode(path: arc); line.strokeColor = UIColor.white.withAlphaComponent(0.6)
            line.lineWidth = max(1.5, cell*0.025); line.lineCap = .round; swirl.addChild(line)
        }
        node.addChild(swirl)
        if !UIAccessibility.isReduceMotionEnabled { swirl.run(.repeatForever(.rotate(byAngle: .pi*2, duration: 1.6))) }
        addChild(node)
    }

    /// Candy wall that cracks on each hard knock and shatters on the third, opening a shortcut.
    private func addBreakable(_ boundary: MazeBoundary) {
        let c = point(boundary.cell), d = vector(boundary.direction)
        let thickness = max(5, cell * 0.13)
        let node = SKNode(); node.name = "breakable"; node.zPosition = 4
        node.position = CGPoint(x: c.x + d.dx*cell/2, y: c.y + d.dy*cell/2)
        if d.dx != 0 { node.zRotation = .pi/2 }
        let slab = SKShapeNode(rectOf: CGSize(width: cell + thickness, height: thickness*1.1), cornerRadius: thickness*0.5)
        slab.name = "slab"
        slab.fillColor = wallStyle.color.mixed(with: .white, amount: 0.35)
        slab.strokeColor = wallStyle.color.mixed(with: Ink.primary, amount: 0.3); slab.lineWidth = 1.5
        node.addChild(slab)
        // Dotted seam marks it as different from ordinary walls.
        let seam = SKShapeNode(path: { let p = CGMutablePath(); p.move(to: CGPoint(x: -cell*0.42, y: 0)); p.addLine(to: CGPoint(x: cell*0.42, y: 0)); return p.copy(dashingWithPhase: 0, lengths: [cell*0.05, cell*0.05]) }())
        seam.strokeColor = Ink.primary.withAlphaComponent(0.35); seam.lineWidth = 1.5; node.addChild(seam)
        node.physicsBody = SKPhysicsBody(rectangleOf: CGSize(width: cell + thickness, height: thickness))
        node.physicsBody?.isDynamic = false; node.physicsBody?.categoryBitMask = 2
        node.physicsBody?.collisionBitMask = 1; node.physicsBody?.friction = 0.2
        addChild(node)
    }
    private func crackWall(animated: Bool) {
        guard let node = childNode(withName: "breakable"), node.physicsBody != nil else { return }
        breakableHits += 1
        if breakableHits >= Self.breakHits {
            node.physicsBody = nil
            guard animated && !UIAccessibility.isReduceMotionEnabled else { node.removeFromParent(); return }
            for i in 0..<6 {
                let piece = SKShapeNode(rectOf: CGSize(width: cell*0.14, height: cell*0.08), cornerRadius: 2)
                piece.fillColor = wallStyle.color.mixed(with: .white, amount: 0.35); piece.strokeColor = .clear
                piece.position = node.convert(CGPoint(x: (CGFloat(i)-2.5)*cell*0.16, y: 0), to: self); piece.zPosition = 9
                addChild(piece)
                let angle = CGFloat(i)*1.05
                piece.run(.sequence([.group([.moveBy(x: cos(angle)*cell*0.4, y: sin(angle)*cell*0.4, duration: 0.4),
                                             .rotate(byAngle: .pi, duration: 0.4), .fadeOut(withDuration: 0.4)]), .removeFromParent()]))
            }
            node.removeFromParent()
            return
        }
        // Each hit adds a visible crack.
        let crack = CGMutablePath()
        let x0 = CGFloat(breakableHits == 1 ? -0.18 : 0.16)*cell
        crack.move(to: CGPoint(x: x0, y: cell*0.07)); crack.addLine(to: CGPoint(x: x0+cell*0.05, y: 0))
        crack.addLine(to: CGPoint(x: x0-cell*0.03, y: -cell*0.02)); crack.addLine(to: CGPoint(x: x0+cell*0.03, y: -cell*0.07))
        let line = SKShapeNode(path: crack); line.strokeColor = Ink.primary.withAlphaComponent(0.7); line.lineWidth = 1.5
        node.addChild(line)
        if animated && !UIAccessibility.isReduceMotionEnabled {
            node.run(.sequence([.moveBy(x: 2, y: 0, duration: 0.03), .moveBy(x: -4, y: 0, duration: 0.05), .moveBy(x: 2, y: 0, duration: 0.03)]))
        }
    }

    private func pitCenter(_ pit: MazePit) -> CGPoint {
        let c = point(pit.cell), d = vector(pit.side)
        return CGPoint(x: c.x + d.dx*cell*0.2, y: c.y + d.dy*cell*0.2)
    }
    /// Mushroom-forest hole against one wall; the other half of the corridor stays safe.
    private func addPit(_ pit: MazePit) {
        let node = SKNode(); node.position = pitCenter(pit); node.zPosition = 0.15
        let rim = SKShapeNode(circleOfRadius: cell*0.19)
        rim.fillColor = UIColor(red: 0.45, green: 0.32, blue: 0.2, alpha: 0.9); rim.strokeColor = .clear; node.addChild(rim)
        let hole = SKShapeNode(circleOfRadius: cell*0.15)
        hole.fillColor = Ink.primary.withAlphaComponent(0.9); hole.strokeColor = .clear; node.addChild(hole)
        let glint = SKShapeNode(circleOfRadius: cell*0.15)
        glint.fillColor = .clear; glint.strokeColor = UIColor.white.withAlphaComponent(0.25); glint.lineWidth = 1.5
        glint.position = CGPoint(x: -1, y: 1); node.addChild(glint)
        addChild(node)
    }
    private func addCheckpoint(_ index: Int) {
        let node = SKNode(); node.name = "checkpoint\(index)"; node.position = point(index); node.zPosition = 0.3
        let pole = SKShapeNode(rectOf: CGSize(width: cell*0.03, height: cell*0.3), cornerRadius: 1)
        pole.position = CGPoint(x: cell*0.24, y: cell*0.12); pole.fillColor = UIColor(white: 0.45, alpha: 1); pole.strokeColor = .clear
        node.addChild(pole)
        let flag = CGMutablePath()
        flag.move(to: CGPoint(x: cell*0.25, y: cell*0.27)); flag.addLine(to: CGPoint(x: cell*0.42, y: cell*0.21))
        flag.addLine(to: CGPoint(x: cell*0.25, y: cell*0.15)); flag.closeSubpath()
        let cloth = SKShapeNode(path: flag); cloth.name = "cloth"; cloth.fillColor = UIColor(white: 0.85, alpha: 1); cloth.strokeColor = .clear
        node.addChild(cloth)
        addChild(node)
    }
    private func markCheckpoints() {
        for checkpoint in checkpoints {
            let cloth = childNode(withName: "checkpoint\(checkpoint.shown)")?.childNode(withName: "cloth") as? SKShapeNode
            cloth?.fillColor = checkpoint.source == respawnSource ? UIColor(red: 0.35, green: 0.78, blue: 0.4, alpha: 1) : UIColor(white: 0.85, alpha: 1)
        }
    }

    /// Cloud bridge over a gap in the sky: it sags while the marble lingers and gives way after a second.
    private func addBridge(_ bridge: MazeBridge) {
        let horizontal = !maze.hasWall(bridge.cell, .east) && !maze.hasWall(bridge.cell, .west)
        let gap = SKShapeNode(rectOf: CGSize(width: cell*0.9, height: cell*0.9), cornerRadius: cell*0.1)
        gap.position = point(bridge.cell); gap.zPosition = 0.12
        gap.fillColor = UIColor(red: 0.45, green: 0.6, blue: 0.85, alpha: 0.75); gap.strokeColor = .clear
        addChild(gap)
        let planks = SKNode(); planks.name = "bridge"; planks.position = point(bridge.cell); planks.zPosition = 0.18
        if horizontal { planks.zRotation = .pi/2 }
        for y in stride(from: -cell*0.36, through: cell*0.36, by: cell*0.18) {
            let plank = SKShapeNode(rectOf: CGSize(width: cell*0.56, height: cell*0.14), cornerRadius: cell*0.06)
            plank.position.y = y; plank.fillColor = UIColor.white.withAlphaComponent(0.95)
            plank.strokeColor = UIColor(red: 0.75, green: 0.82, blue: 0.95, alpha: 1); plank.lineWidth = 1
            planks.addChild(plank)
        }
        addChild(planks)
    }

    private func addPortal(_ index: Int, exit: Bool) {
        let node = SKNode(); node.name = exit ? "portalExit" : "portalEntrance"
        node.position = point(index); node.zPosition = 0.25
        let inner = exit ? palette.accent : UIColor(red: 0.55, green: 0.35, blue: 0.95, alpha: 1)
        let disc = SKShapeNode(circleOfRadius: cell*0.30)
        disc.fillColor = inner.withAlphaComponent(exit ? 0.18 : 0.4); disc.strokeColor = inner; disc.lineWidth = 2
        node.addChild(disc)
        let swirl = SKNode()
        for i in 0..<3 {
            let arc = CGMutablePath()
            arc.addArc(center: .zero, radius: cell*CGFloat(0.12 + Double(i)*0.06), startAngle: CGFloat(i)*2.1, endAngle: CGFloat(i)*2.1 + 2.4, clockwise: false)
            let line = SKShapeNode(path: arc); line.strokeColor = UIColor.white.withAlphaComponent(0.85)
            line.lineWidth = max(1.5, cell*0.03); line.lineCap = .round; swirl.addChild(line)
        }
        node.addChild(swirl)
        if !UIAccessibility.isReduceMotionEnabled {
            // Entrance swirls inward, exit outward.
            swirl.run(.repeatForever(.rotate(byAngle: exit ? -.pi*2 : .pi*2, duration: 2.4)))
        }
        addChild(node)
    }

    private func checkFeatures() {
        if !collected, let collectibleCell,
           hypot(ball.position.x - point(displayedCell(collectibleCell)).x, ball.position.y - point(displayedCell(collectibleCell)).y) <= cell * 0.40 {
            collected = true
            if let node = childNode(withName: "collectible") {
                node.run(.sequence([.group([.scale(to: 1.6, duration: 0.2), .fadeOut(withDuration: 0.2)]), .removeFromParent()]))
            }
            onCollect?()
        }
        let underground = air == nil && tunnels.contains { tunnel in
            let frame = tunnelFrame(tunnel)
            let along = frame.length/2 + cell*0.39, across = cell*0.29
            return abs(ball.position.x - frame.center.x) < (tunnel.horizontal ? along : across)
                && abs(ball.position.y - frame.center.y) < (tunnel.horizontal ? across : along)
        }
        if underground != self.underground && air == nil {
            self.underground = underground
            emit(underground ? .tunnelIn : .tunnelOut)
            if !underground { puff(at: ball.position, color: palette.accent) }
        }
        guard !falling else { return }
        if air == nil {
            for checkpoint in checkpoints where checkpoint.source != respawnSource && distance(to: checkpoint.shown) <= cell*0.36 {
                respawnSource = checkpoint.source; markCheckpoints(); emit(.checkpoint)
            }
            if let pit = pits.first(where: { p in hypot(ball.position.x-pitCenter(p).x, ball.position.y-pitCenter(p).y) < cell*0.13 }) {
                fall(into: pitCenter(pit), respawn: point(displayedCell(respawnSource)))
                return
            }
        }
        if let bridge, !bridgeDown {
            let on = air == nil && cellIndex(ball.position) == bridge.cell
            bridgeTime = on ? bridgeTime + 1.0/60 : max(0, bridgeTime - 2.0/60)
            if let planks = childNode(withName: "bridge") {
                planks.setScale(1 - min(1, bridgeTime/1.2)*0.12)
                planks.alpha = 1 - min(1, bridgeTime/1.2)*0.4
            }
            if bridgeTime >= 1.2 {
                bridgeDown = true
                fall(into: point(bridge.cell), respawn: point(bridge.retreat)) { [weak self] in
                    guard let self else { return }
                    self.bridgeDown = false; self.bridgeTime = 0
                    self.childNode(withName: "bridge")?.run(.group([.scale(to: 1, duration: 0.3), .fadeIn(withDuration: 0.3)]))
                }
                return
            }
        }
        if air == nil, let gate, !gateOpen, distance(to: gate.lever) <= cell*0.32 {
            openGate(animated: true); emit(.lever)
        }
        if air == nil, let portals, distance(to: portals.entrance) <= cell*0.24 {
            puff(at: ball.position, color: UIColor(red: 0.55, green: 0.35, blue: 0.95, alpha: 1))
            ball.position = point(portals.exit); previousBallPosition = ball.position
            puff(at: ball.position, color: palette.accent)
            if !UIAccessibility.isReduceMotionEnabled {
                ball.alpha = 0.2; ball.run(.fadeIn(withDuration: 0.25))
            }
            emit(.portal)
        }
        ballShadow.isHidden = self.underground
        tunnelMarker.isHidden = !self.underground; tunnelMarker.position = ball.position
    }

    /// The marble drops out of sight, then rolls back in at `respawn` with no speed.
    private func fall(into hole: CGPoint, respawn: CGPoint, completion: (() -> Void)? = nil) {
        falling = true; emit(.fall)
        ball.physicsBody?.velocity = .zero; ball.physicsBody?.isDynamic = false
        ballShadow.isHidden = true
        let reset = SKAction.run { [weak self] in
            guard let self else { return }
            self.ball.position = respawn; self.previousBallPosition = respawn
            self.ball.setScale(1); self.ball.alpha = 1
            self.ball.physicsBody?.isDynamic = !self.finished
            self.ballShadow.isHidden = false; self.falling = false
            self.puff(at: respawn, color: self.palette.accent); completion?()
        }
        if UIAccessibility.isReduceMotionEnabled {
            ball.run(.sequence([.wait(forDuration: 0.25), reset]))
        } else {
            ball.run(.sequence([.group([.move(to: hole, duration: 0.3), .scale(to: 0.3, duration: 0.3), .fadeAlpha(to: 0.1, duration: 0.3)]),
                                .wait(forDuration: 0.2), reset]))
        }
    }
    private func distance(to index: Int) -> CGFloat {
        let c = point(index); return hypot(ball.position.x - c.x, ball.position.y - c.y)
    }

    func showHint() {
        childNode(withName: "hint")?.removeFromParent()
        let hints = SKNode(); hints.name = "hint"; hints.zPosition = 0.8
        let route = maze.path(from: cellIndex(ball.position), to: maze.cells.count-1)
        let line = CGMutablePath()
        for (i, index) in route.enumerated() {
            if i == 0 { line.move(to: point(index)) } else { line.addLine(to: point(index)) }
        }
        let trail = SKShapeNode(path: line.copy(dashingWithPhase: 0, lengths: [0.1, cell*0.22]))
        trail.strokeColor = palette.accent.withAlphaComponent(0.8); trail.lineWidth = max(3, cell*0.08)
        trail.lineCap = .round; trail.lineJoin = .round
        hints.addChild(trail)
        hints.alpha = 0
        addChild(hints); hints.run(.sequence([.fadeIn(withDuration: 0.25), .wait(forDuration: 3), .fadeOut(withDuration: 0.8), .removeFromParent()]))
    }

    override func update(_ time: TimeInterval) {
        lastTime = time
        guard !isPaused && !finished else { return }
        // Low-pass the sensor so tiny hand tremors do not jitter the marble.
        // The 30 ms time constant keeps response immediate.
        let dt = lastUpdate.map { min(1, max(0, time - $0)) } ?? 1
        lastUpdate = time
        let target = touchInput ?? input
        let k = CGFloat(1 - exp(-dt / 0.03))
        smoothedInput = CGPoint(x: smoothedInput.x + (target.x - smoothedInput.x)*k, y: smoothedInput.y + (target.y - smoothedInput.y)*k)
        let value = smoothedInput
        // Soft dead zone: no step in force when leaving the level position.
        func axis(_ v: CGFloat) -> CGFloat {
            let magnitude = max(0, abs(v) - 0.018)
            return max(-0.65, min(0.65, v < 0 ? -magnitude : magnitude))
        }
        physicsWorld.gravity = CGVector(dx: axis(value.x)*13*sensitivity, dy: axis(value.y)*13*sensitivity)
        applyFloor(dt: CGFloat(min(dt, 1.0/30)))
        updateShutter()
        if let body = ball.physicsBody {
            // Boost and spring launches may briefly exceed the normal rolling limit.
            let speed = hypot(body.velocity.dx, body.velocity.dy), limit = cell*(air == nil ? 3.5 : 4.2)
            if speed > limit { body.velocity = CGVector(dx: body.velocity.dx*limit/speed, dy: body.velocity.dy*limit/speed) }
        }
        checkGoal()
    }
    /// Surface effects for the ball's current cell: slope force, pads, tunnel slickness and flight.
    private func applyFloor(dt: CGFloat) {
        guard let body = ball.physicsBody, !falling else { return }
        if var flight = air {
            // Little air control and no rolling resistance while the marble is up.
            physicsWorld.gravity.dx *= 0.25; physicsWorld.gravity.dy *= 0.25
            body.linearDamping = 0
            flight.vz -= Self.airGravity*dt; flight.z += flight.vz*dt
            if flight.z <= 0 {
                if !flight.landed {
                    emit(.land); puff(at: ball.position, color: Ink.primary.withAlphaComponent(0.4))
                    body.velocity = CGVector(dx: body.velocity.dx*0.82, dy: body.velocity.dy*0.82)
                }
                // One small rebound, then settle.
                if !flight.landed { flight = (0, -flight.vz*0.28, true) } else { air = nil; return }
            }
            air = flight; slopeHeight = 0; return
        }
        var damping = CGFloat(theme.floorDamping)
        let here = cellIndex(ball.position)
        let center = point(here)
        let local = CGVector(dx: (ball.position.x-center.x)/cell, dy: (ball.position.y-center.y)/cell)
        var featureCell: Int?
        slopeHeight = 0
        if let slope = slopes.first(where: { $0.cell == here }) {
            let d = vector(slope.downhill)
            let along = Double(local.dx*d.dx + local.dy*d.dy), across = abs(local.dx*d.dy - local.dy*d.dx)
            if across <= 0.325 && abs(along) <= 0.5 {
                let w = CGFloat(MazeSlope.weight(along: along))
                physicsWorld.gravity.dx += CGFloat(slope.acceleration.x)*w
                physicsWorld.gravity.dy += CGFloat(slope.acceleration.y)*w
                // Fading by the lip weight keeps the depth cue continuous at both cell edges.
                slopeHeight = CGFloat(MazeSlope.height(along: along))*w; slopeDownhill = d
                featureCell = here
            }
        }
        if let fan, fan.cells.contains(here) {
            // Headwind below the weakest full tilt, so it can always be pushed through.
            let d = vector(fan.direction)
            physicsWorld.gravity.dx += d.dx*3.2; physicsWorld.gravity.dy += d.dy*3.2
        }
        if let attractor, here == attractor || maze.neighbors(of: attractor).contains(here) {
            let c = point(attractor)
            let dx = c.x - ball.position.x, dy = c.y - ball.position.y, distance = max(cell*0.15, hypot(dx, dy))
            let pull = 3.0 * max(0, 1 - distance/(cell*1.6)) + 0.6
            physicsWorld.gravity.dx += dx/distance*pull; physicsWorld.gravity.dy += dy/distance*pull
        }
        if let pad = pads.first(where: { $0.cell == here }), abs(local.dx) < 0.42 && abs(local.dy) < 0.42 {
            let d = vector(pad.direction), entered = activeFeatureCell != here
            switch pad.kind {
            case .spring where entered && MazePlayRules.padLaunches(alongSpeed: Double(body.velocity.dx*d.dx + body.velocity.dy*d.dy)):
                // Hop forward along the corridor: about 1.6 cells over a 0.55 s flight.
                let along = body.velocity.dx*d.dx + body.velocity.dy*d.dy
                let push = max(along, cell*2.9)
                body.velocity = CGVector(dx: d.dx*push + body.velocity.dx*abs(d.dy)*0.5, dy: d.dy*push + body.velocity.dy*abs(d.dx)*0.5)
                air = (0.001, Self.airGravity*0.275, false)
                emit(.spring); bounce(pad: here)
            case .boost where entered && MazePlayRules.padLaunches(alongSpeed: Double(body.velocity.dx*d.dx + body.velocity.dy*d.dy)):
                let along = body.velocity.dx*d.dx + body.velocity.dy*d.dy
                let add = max(0, cell*3.3 - along)
                body.velocity = CGVector(dx: body.velocity.dx + d.dx*add, dy: body.velocity.dy + d.dy*add)
                emit(.boost); bounce(pad: here)
            case .current:
                // Below the weakest full tilt, so an opposing current can always be beaten.
                physicsWorld.gravity.dx += d.dx*3.4; physicsWorld.gravity.dy += d.dy*3.4
            case .ice: damping = 0.04
            case .mud: damping = 4.2
            default: break
            }
            featureCell = here
        }
        if underground { damping = min(damping, 0.35) }
        body.linearDamping = damping
        if featureCell != activeFeatureCell {
            if let featureCell, slopes.contains(where: { $0.cell == featureCell }) { emit(.slope) }
            activeFeatureCell = featureCell
        }
    }
    private func emit(_ event: MazeFeatureEvent) {
        DispatchQueue.main.async { [weak self] in self?.onFeature?(event) }
    }
    private func bounce(pad cell: Int) {
        guard !UIAccessibility.isReduceMotionEnabled, let node = childNode(withName: "pad\(cell)") else { return }
        node.removeAction(forKey: "bounce")
        node.run(.sequence([.scale(to: 0.82, duration: 0.05), .scale(to: 1.12, duration: 0.1), .scale(to: 1, duration: 0.12)]), withKey: "bounce")
    }
    private func puff(at position: CGPoint, color: UIColor) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let ring = SKShapeNode(circleOfRadius: cell*0.16)
        ring.position = position; ring.zPosition = 9; ring.lineWidth = 2
        ring.strokeColor = color; ring.fillColor = .clear; addChild(ring)
        ring.run(.sequence([.group([.scale(to: 2.2, duration: 0.35), .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
    }

    private func checkGoal() {
        guard !finished && !isPaused else { return }
        if MazePlayRules.goalReached(distance: Double(hypot(ball.position.x-goal.x, ball.position.y-goal.y)),
                                     ballRadius: Double(cell*0.48*0.405), goalRadius: Double(cell*0.33)) {
            celebrate()
        }
    }
    override func didSimulatePhysics() {
        if !isPaused && !finished && air == nil {
            rolling.move(dx: Double(ball.position.x-previousBallPosition.x),
                         dy: Double(ball.position.y-previousBallPosition.y), radius: Double(cell*0.48*0.405))
            updateRollUniform()
        }
        previousBallPosition = ball.position
        updateShadow(); checkFeatures(); checkGoal()
    }
    private func updateRollUniform() {
        let q = rolling.orientation
        rollUniform.vectorFloat4Value = SIMD4(Float(q.x), Float(q.y), Float(q.z), Float(q.w))
    }

    // Reproject the theme artwork onto a rotating sphere; illumination stays in world space.
    // The two hemispheres share the theme motif, rather than exposing an empty back face.
    private static let rollingShader = """
    void main() {
        vec2 p = (v_tex_coord - vec2(0.5)) / 0.40625;
        float r2 = dot(p, p);
        if (r2 >= 1.0) { gl_FragColor = vec4(0.0); }
        else {
        vec3 normal = vec3(p, sqrt(max(0.0, 1.0-r2)));
        vec4 inverseRoll = vec4(-u_roll.xyz, u_roll.w);
        vec3 local = normal + 2.0 * cross(inverseRoll.xyz,
            cross(inverseRoll.xyz, normal) + inverseRoll.w * normal);
        vec2 uv = vec2(0.5) + local.xy * 0.399;
        vec4 surface = texture2D(u_texture, uv);
        vec3 light = normalize(vec3(-0.45, 0.55, 0.85));
        float diffuse = max(0.0, dot(normal, light));
        vec3 halfway = normalize(light + vec3(0.0, 0.0, 1.0));
        float specular = pow(max(0.0, dot(normal, halfway)), 65.0);
        float rim = pow(1.0-normal.z, 3.0);
        vec3 color = surface.rgb * (0.70 + 0.30 * diffuse);
        color = mix(color, vec3(1.0), 0.48*specular + 0.13*rim);
        float alpha = 1.0-smoothstep(0.965, 1.0, r2);
        gl_FragColor = vec4(color * alpha, alpha) * v_color_mix.a;
        }
    }
    """

    private func celebrate() {
        guard !finished else { return }
        finished = true; ball.physicsBody?.velocity = .zero; ball.physicsBody?.isDynamic = false
        physicsWorld.gravity = .zero
        ball.run(.move(to: goal, duration: 0.15))
        if !UIAccessibility.isReduceMotionEnabled {
            ball.run(.sequence([.scale(to: 1.18, duration: 0.18), .scale(to: 1, duration: 0.25)]))
            let ripple = SKShapeNode(circleOfRadius: cell*0.3)
            ripple.position = goal; ripple.zPosition = 15; ripple.strokeColor = Ink.gold; ripple.lineWidth = 3; ripple.fillColor = .clear
            addChild(ripple)
            ripple.run(.sequence([.group([.scale(to: 2.6, duration: 0.6), .fadeOut(withDuration: 0.6)]), .removeFromParent()]))
            for i in 0..<12 {
                let star = SKShapeNode(path: Self.starPath(radius: cell*0.055))
                star.position = goal; star.zPosition = 16
                star.fillColor = i%2 == 0 ? Ink.gold : palette.accent
                star.strokeColor = .clear; addChild(star)
                let angle = CGFloat(i) * .pi/6
                star.run(.sequence([.group([.moveBy(x: cos(angle)*cell*0.65, y: sin(angle)*cell*0.65, duration: 0.55), .fadeOut(withDuration: 0.7), .rotate(byAngle: .pi, duration: 0.7)]), .removeFromParent()]))
            }
        }
        DispatchQueue.main.async { [weak self] in self?.onWin?() }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        guard !finished && !isPaused else { return }
        if (contact.bodyA.categoryBitMask | contact.bodyB.categoryBitMask) == (1 | 4) {
            celebrate(); return
        }
        let hitBreakable = contact.bodyA.node?.name == "breakable" || contact.bodyB.node?.name == "breakable"
        if hitBreakable && contact.collisionImpulse > 0.15 && lastTime - lastCrack > 0.3 {
            // Smashing the candy wall is the point, so these knocks are not counted against you.
            lastCrack = lastTime
            let impulse = contact.collisionImpulse, hitPoint = contact.contactPoint
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.crackWall(animated: true)
                self.emit(self.breakableHits >= Self.breakHits ? .breakWall : .crack)
                self.showImpact(at: hitPoint, strength: min(0.65, impulse/6))
            }
            return
        }
        if impactCounter.record(impulse: Double(contact.collisionImpulse), time: lastTime) { onCountedImpact?() }
        guard contact.collisionImpulse > 0.06, lastTime-lastImpact > 0.14 else { return }
        lastImpact = lastTime
        let strength = min(0.65, contact.collisionImpulse/6)
        let hitPoint = contact.contactPoint
        DispatchQueue.main.async { [weak self] in self?.showImpact(at: hitPoint, strength: strength) }
        DispatchQueue.main.async { [weak self] in self?.onImpact?(strength) }
    }
    /// Wall hit: the marble squashes against the wall, a few dust specks fly off it
    /// and the wall face flashes briefly. Scale is used so the sprite size stays the depth cue.
    private func showImpact(at contactPoint: CGPoint, strength: CGFloat) {
        guard !UIAccessibility.isReduceMotionEnabled, strength > 0.03 else { return }
        let k = min(1, strength/0.4)
        let squash = 1 - 0.16*k, stretch = 1 + 0.10*k
        let horizontalHit = abs(ball.position.x - contactPoint.x) > abs(ball.position.y - contactPoint.y)
        ball.removeAction(forKey: "squash")
        ball.run(.sequence([
            .group([.scaleX(to: horizontalHit ? squash : stretch, duration: 0.05), .scaleY(to: horizontalHit ? stretch : squash, duration: 0.05)]),
            .group([.scaleX(to: 1, duration: 0.16), .scaleY(to: 1, duration: 0.16)])
        ]), withKey: "squash")
        let flash = SKShapeNode(rectOf: horizontalHit ? CGSize(width: cell*0.06, height: cell*0.34) : CGSize(width: cell*0.34, height: cell*0.06), cornerRadius: cell*0.03)
        flash.position = contactPoint; flash.zPosition = 5; flash.strokeColor = .clear
        flash.fillColor = UIColor.white.withAlphaComponent(0.4 + 0.5*k); addChild(flash)
        flash.run(.sequence([.group([.scale(to: 1.35, duration: 0.22), .fadeOut(withDuration: 0.22)]), .removeFromParent()]))
        // Specks fly back toward the marble's side of the wall.
        let toBall = CGVector(dx: ball.position.x - contactPoint.x, dy: ball.position.y - contactPoint.y)
        let length = max(0.001, hypot(toBall.dx, toBall.dy))
        let away = CGVector(dx: toBall.dx/length, dy: toBall.dy/length)
        for i in 0..<(2 + Int(k*3)) {
            let speck = SKShapeNode(circleOfRadius: cell*0.025)
            speck.position = contactPoint; speck.zPosition = 9; speck.strokeColor = .clear
            speck.fillColor = wallStyle.color.mixed(with: .white, amount: 0.3)
            addChild(speck)
            let spread = CGFloat(i - 2)*0.45
            let dx = (away.dx - away.dy*spread)*cell*0.22*(0.6+k), dy = (away.dy + away.dx*spread)*cell*0.22*(0.6+k)
            speck.run(.sequence([.group([.moveBy(x: dx, y: dy, duration: 0.25), .fadeOut(withDuration: 0.25), .scale(to: 0.4, duration: 0.25)]), .removeFromParent()]))
        }
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isPaused && !finished else { return }
        dragOrigin = touches.first?.location(in: self); touchInput = .zero
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isPaused && !finished, let origin = dragOrigin, let point = touches.first?.location(in: self) else { return }
        let scale = min(size.width, size.height)*0.28
        touchInput = CGPoint(x: (point.x-origin.x)/scale, y: (point.y-origin.y)/scale)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { dragOrigin = nil; touchInput = nil }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { dragOrigin = nil; touchInput = nil }

    private static func starPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<10 {
            let angle = CGFloat(i) * .pi/5 + .pi/2, r = radius*(i%2 == 0 ? 1 : 0.47)
            let p = CGPoint(x: cos(angle)*r, y: sin(angle)*r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath(); return path
    }

    private static var marbleTextures: [MazeTheme: SKTexture] = [:]

    private static func radialTexture(size: CGFloat, colors: [UIColor], locations: [CGFloat]) -> SKTexture {
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { renderer in
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: locations)!
            let c = CGPoint(x: size/2, y: size/2)
            renderer.cgContext.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: size/2, options: [])
        }
        return SKTexture(image: image)
    }
    /// Soft blurred ellipse used for contact shadows (stretched per use).
    private static let softShadow = radialTexture(size: 64, colors: [Ink.primary.withAlphaComponent(0.55), Ink.primary.withAlphaComponent(0.25), Ink.primary.withAlphaComponent(0)], locations: [0, 0.45, 1])
    private static let glow = radialTexture(size: 96, colors: [Ink.goldLight.withAlphaComponent(0.9), Ink.gold.withAlphaComponent(0.35), Ink.gold.withAlphaComponent(0)], locations: [0, 0.4, 1])
    private static let goalCup: SKTexture = {
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let size: CGFloat = 96
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { renderer in
            let ctx = renderer.cgContext
            let rect = CGRect(x: 6, y: 6, width: size-12, height: size-12)
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: UIColor.white.withAlphaComponent(0.8).cgColor)
            Ink.goldLight.mixed(with: .white, amount: 0.4).setFill(); UIBezierPath(ovalIn: rect).fill()
            ctx.setShadow(offset: .zero, blur: 0)
            ctx.saveGState(); UIBezierPath(ovalIn: rect).addClip()
            ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 6, color: Ink.goldDeep.withAlphaComponent(0.55).cgColor)
            let ring = UIBezierPath(rect: rect.insetBy(dx: -12, dy: -12)); ring.append(UIBezierPath(ovalIn: rect)); ring.usesEvenOddFillRule = true
            UIColor.black.setFill(); ring.fill()
            ctx.restoreGState()
            Ink.gold.withAlphaComponent(0.8).setStroke()
            let rim = UIBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)); rim.lineWidth = 2; rim.stroke()
        }
        return SKTexture(image: image)
    }()

    private func marbleTexture() -> SKTexture {
        if let cached = Self.marbleTextures[theme] { return cached }
        guard let image = UIImage(named: theme.ballAsset), let cgImage = image.cgImage else {
            assertionFailure("Missing marble sprite: \(theme.ballAsset)")
            return SKTexture(imageNamed: theme.ballAsset)
        }
        // Generated padding varies slightly. Fit its opaque silhouette to the same
        // 104/128 diameter as the physics body, so each theme has identical clearance.
        let width = cgImage.width, height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width*height*4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y*width+x)*4+3] > 128 {
                minX = min(minX, x); minY = min(minY, y)
                maxX = max(maxX, x); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY,
              let cropped = cgImage.cropping(to: CGRect(x: minX, y: minY, width: maxX-minX+1, height: maxY-minY+1)) else {
            return SKTexture(image: image)
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let normalized = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128), format: format).image { _ in
            let rect = CGRect(x: 12, y: 12, width: 104, height: 104)
            UIBezierPath(ovalIn: rect).addClip()
            UIImage(cgImage: cropped).draw(in: rect)
        }
        let texture = SKTexture(image: normalized)
        Self.marbleTextures[theme] = texture
        return texture
    }

}
