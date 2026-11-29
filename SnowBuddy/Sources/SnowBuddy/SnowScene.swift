import AppKit
import SpriteKit

enum Textures {
    /// Soft round snowflake.
    static let flake: SKTexture = {
        let img = renderCGImage(width: 32, height: 32) { ctx in
            if let g = makeGradient([rgb(0xFFFFFF, 1), rgb(0xFFFFFF, 0.85), rgb(0xFFFFFF, 0)], [0, 0.4, 1]) {
                ctx.drawRadialGradient(g, startCenter: pt(16, 16), startRadius: 0, endCenter: pt(16, 16), endRadius: 16, options: [])
            }
        }
        return img.map { SKTexture(cgImage: $0) } ?? SKTexture()
    }()

    /// Harder lump of snow, used when caps crumble off a window.
    static let chunk: SKTexture = {
        let img = renderCGImage(width: 24, height: 24) { ctx in
            ctx.fillCircle(pt(12, 12), 10.5, rgb(0xC9D7EA))
            ctx.fillCircle(pt(11, 13), 9.5, rgb(0xFFFFFF))
        }
        return img.map { SKTexture(cgImage: $0) } ?? SKTexture()
    }()
}

/// Falling snow, window caps, the drift above the Dock and the snow plow.
final class SnowScene: SKScene {
    private let farFlakes = SKEmitterNode()
    private let nearFlakes = SKEmitterNode()
    private let capsShadow = SKShapeNode()
    private let capsNode = SKShapeNode()
    private let driftShadow = SKShapeNode()
    private let driftNode = SKShapeNode()
    private var groomer: Groomer?

    private var drift: [CGFloat] = []
    private var driftMax: [CGFloat] = []
    private var driftRate: [CGFloat] = []
    private let column: CGFloat = 6

    private var lastTime: TimeInterval = 0
    private var redrawCountdown: TimeInterval = 0
    private var wind: CGFloat = 0
    private var windTarget: CGFloat = 5
    private var windCountdown: TimeInterval = 0

    var dockBase: CGFloat = 0 {
        didSet {
            guard abs(dockBase - oldValue) > 0.5 else { return }
            groomer?.position.y = dockBase - 1
            redrawDrift()
        }
    }
    /// x of the snowman when it stands on the drift (the plow turns around before it).
    var obstacleX: CGFloat?
    var snowing = true { didSet { applyRates() } }
    var intensity: CGFloat = 1 { didSet { applyRates() } }
    var showGroomer = true { didSet { groomer?.isHidden = !showGroomer } }

    init(size: CGSize, withGroomer: Bool) {
        super.init(size: size)
        anchorPoint = .zero
        scaleMode = .resizeFill
        backgroundColor = .clear

        let n = Int(size.width / column) + 2
        let seed = CGFloat.random(in: 0...100)
        drift = (0..<n).map { _ in CGFloat.random(in: 1...3) }
        driftMax = (0..<n).map { i in
            let x = CGFloat(i)
            return 17 + 6 * sin(x * 0.045 + seed) + 4 * sin(x * 0.17 + seed * 2)
        }
        driftRate = (0..<n).map { _ in CGFloat.random(in: 0.6...1.4) }

        for node in [capsShadow, driftShadow] {
            node.fillColor = NSColor(calibratedRed: 0.45, green: 0.56, blue: 0.74, alpha: 0.35)
            node.strokeColor = .clear
            node.position = CGPoint(x: 0, y: -1.5)
            node.zPosition = 1
            addChild(node)
        }
        for node in [capsNode, driftNode] {
            node.fillColor = NSColor(calibratedRed: 0.97, green: 0.98, blue: 1.0, alpha: 1)
            node.strokeColor = NSColor(calibratedRed: 0.74, green: 0.81, blue: 0.92, alpha: 0.9)
            node.lineWidth = 0.8
            node.isAntialiased = true
            node.zPosition = 2
            addChild(node)
        }

        configure(farFlakes, scale: 0.13, scaleRange: 0.08, speed: 42, speedRange: 18, alpha: 0.6, z: 5)
        configure(nearFlakes, scale: 0.24, scaleRange: 0.1, speed: 85, speedRange: 30, alpha: 0.92, z: 6)
        applyRates()
        farFlakes.advanceSimulationTime(TimeInterval(farFlakes.particleLifetime))
        nearFlakes.advanceSimulationTime(TimeInterval(nearFlakes.particleLifetime))

        if withGroomer {
            let g = Groomer()
            g.position = CGPoint(x: size.width * 0.3, y: dockBase - 1)
            g.zPosition = 3
            addChild(g)
            g.attachSpray(to: self)
            groomer = g
        }
        redrawDrift()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Snowfall

    private func configure(_ e: SKEmitterNode, scale: CGFloat, scaleRange: CGFloat, speed: CGFloat,
                           speedRange: CGFloat, alpha: CGFloat, z: CGFloat) {
        e.particleTexture = Textures.flake
        e.particleColor = .white
        e.particleColorBlendFactor = 1
        e.particleBlendMode = .alpha
        e.particleScale = scale
        e.particleScaleRange = scaleRange
        e.particleAlpha = alpha
        e.particleAlphaRange = 0.25
        e.particleSpeed = speed
        e.particleSpeedRange = speedRange
        e.emissionAngle = -.pi / 2
        e.emissionAngleRange = 0.35
        e.particleLifetime = (size.height + 80) / max(10, speed - speedRange / 2)
        e.particlePositionRange = CGVector(dx: size.width * 1.4, dy: 0)
        e.position = CGPoint(x: size.width / 2, y: size.height + 20)
        e.yAcceleration = -4
        e.zPosition = z
        addChild(e)
    }

    private func applyRates() {
        let base = size.width / 1440
        let k = snowing ? intensity * base : 0
        farFlakes.particleBirthRate = 24 * k
        nearFlakes.particleBirthRate = 11 * k
    }

    // MARK: Frame update

    override func update(_ currentTime: TimeInterval) {
        let dt = lastTime == 0 ? 1.0 / 30 : min(0.1, currentTime - lastTime)
        lastTime = currentTime
        let fdt = CGFloat(dt)

        windCountdown -= dt
        if windCountdown <= 0 {
            windTarget = CGFloat.random(in: -16...16)
            windCountdown = Double.random(in: 4...10)
        }
        wind += (windTarget - wind) * min(1, fdt * 0.4)
        farFlakes.xAcceleration = wind * 0.6
        nearFlakes.xAcceleration = wind

        if snowing {
            let g = fdt * 0.22 * intensity
            for i in drift.indices where drift[i] < driftMax[i] {
                drift[i] = min(driftMax[i], drift[i] + g * driftRate[i])
            }
        }

        if let gr = groomer, !gr.isHidden {
            let span = gr.update(dt: fdt, width: size.width, obstacleX: obstacleX)
            var removed: CGFloat = 0
            let a = max(0, Int(span.lowerBound / column))
            let b = min(drift.count - 1, Int(span.upperBound / column))
            if a <= b {
                for i in a...b where drift[i] > 2.5 {
                    removed += drift[i] - 2.5
                    drift[i] = 2.5
                }
            }
            gr.spray(amount: removed)
        }

        redrawCountdown -= dt
        if redrawCountdown <= 0 {
            redrawCountdown = 0.12
            smoothDrift()
            redrawDrift()
        }
    }

    // MARK: Drift above the Dock

    func surfaceHeight(atLocalX x: CGFloat) -> CGFloat {
        guard !drift.isEmpty else { return dockBase }
        let i = min(drift.count - 1, max(0, Int(x / column)))
        return dockBase + drift[i] * 0.8
    }

    func clearDrift() {
        for i in drift.indices where drift[i] > 3 {
            if i % 4 == 0 {
                shakeOff(x0: CGFloat(i) * column, x1: CGFloat(i + 4) * column, y: dockBase, height: drift[i], seed: 0, slab: false)
            }
            drift[i] = 1.5
        }
        redrawDrift()
    }

    private func smoothDrift() {
        guard drift.count > 2 else { return }
        var out = drift
        for i in 1..<(drift.count - 1) {
            out[i] = drift[i] * 0.84 + (drift[i - 1] + drift[i + 1]) * 0.08
        }
        drift = out
    }

    private func redrawDrift() {
        guard !drift.isEmpty else { return }
        let base = dockBase
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -2, y: base - 2))
        var prev = CGPoint(x: -2, y: base + drift[0])
        p.addLine(to: prev)
        for i in 1..<drift.count {
            let cur = CGPoint(x: CGFloat(i) * column, y: base + drift[i])
            p.addQuadCurve(to: midpoint(prev, cur), control: prev)
            prev = cur
        }
        p.addLine(to: prev)
        p.addLine(to: CGPoint(x: prev.x, y: base - 2))
        p.closeSubpath()
        driftNode.path = p
        driftShadow.path = p
    }

    // MARK: Caps on windows

    static func capPath(x0: CGFloat, x1: CGFloat, y: CGFloat, h: CGFloat, seed: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let w = x1 - x0
        let steps = max(3, Int(w / 9))
        var pts: [CGPoint] = []
        pts.reserveCapacity(steps + 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = x0 + w * t
            let edge = min(1, min(t, 1 - t) * w / 12)
            let wob = 0.82 + 0.12 * sin(seed * 1.7 + x * 0.09) + 0.06 * sin(seed * 3.1 + x * 0.31)
            pts.append(CGPoint(x: x, y: y + h * wob * (0.3 + 0.7 * sqrt(edge))))
        }
        p.move(to: CGPoint(x: x0 - 1.5, y: y - 1.5))
        p.addLine(to: pts[0])
        var prev = pts[0]
        for cur in pts.dropFirst() {
            p.addQuadCurve(to: midpoint(prev, cur), control: prev)
            prev = cur
        }
        p.addLine(to: prev)
        p.addLine(to: CGPoint(x: x1 + 1.5, y: y - 1.5))
        p.closeSubpath()
        return p
    }

    /// Segments are already in this scene's coordinates.
    func updateCaps(_ segments: [SnowWorld.Segment]) {
        let path = CGMutablePath()
        for s in segments where s.height > 0.4 {
            path.addPath(Self.capPath(x0: s.x0, x1: s.x1, y: s.y, h: s.height, seed: s.seed))
        }
        capsNode.path = path
        capsShadow.path = path
    }

    /// The cap on a moved/closed window crumbles and falls.
    func shakeOff(x0: CGFloat, x1: CGFloat, y: CGFloat, height: CGFloat, seed: CGFloat, slab: Bool = true) {
        guard x1 > x0 else { return }
        if slab {
            let slabNode = SKShapeNode(path: Self.capPath(x0: x0, x1: x1, y: y, h: height, seed: seed))
            slabNode.fillColor = capsNode.fillColor
            slabNode.strokeColor = capsNode.strokeColor
            slabNode.lineWidth = 0.8
            slabNode.zPosition = 4
            addChild(slabNode)
            let drop = SKAction.moveBy(x: 0, y: -46, duration: 0.35)
            drop.timingMode = .easeIn
            slabNode.run(.sequence([.group([drop, .fadeOut(withDuration: 0.35)]), .removeFromParent()]))
        }
        let count = Int(min(80, max(10, (x1 - x0) / 6)))
        for _ in 0..<count {
            let s = CGFloat.random(in: 2...6)
            let node = SKSpriteNode(texture: Textures.chunk, size: CGSize(width: s, height: s))
            node.position = CGPoint(x: CGFloat.random(in: x0...x1), y: y + CGFloat.random(in: 0...max(1, height)))
            node.zPosition = 4
            addChild(node)
            let duration = Double.random(in: 0.7...1.4)
            let fall = SKAction.moveBy(x: CGFloat.random(in: -26...26) + wind * 0.8,
                                       y: -CGFloat.random(in: 110...320), duration: duration)
            fall.timingMode = .easeIn
            let fade = SKAction.sequence([.wait(forDuration: duration * 0.55), .fadeOut(withDuration: duration * 0.45)])
            node.run(.sequence([.group([fall, fade]), .removeFromParent()]))
        }
    }
}
