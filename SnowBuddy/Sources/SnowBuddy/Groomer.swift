import AppKit
import SpriteKit

/// A little yellow tracked snow groomer that drives along the Dock and plows the drift.
final class Groomer: SKNode {
    static let size = CGSize(width: 72, height: 40)

    private let body: SKSpriteNode
    private let beacon: SKSpriteNode
    private let sprayEmitter = SKEmitterNode()
    private let frames: [SKTexture]
    private var frameClock: CGFloat = 0
    private var frameIndex = 0
    private var pause: CGFloat = 0
    private let driveSpeed: CGFloat = 52
    private(set) var direction: CGFloat = 1

    override init() {
        frames = [Groomer.makeTexture(phase: 0), Groomer.makeTexture(phase: 1)]
        body = SKSpriteNode(texture: frames[0], size: Groomer.size)
        beacon = SKSpriteNode(texture: Textures.flake, size: CGSize(width: 11, height: 11))
        super.init()

        body.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(body)

        beacon.color = NSColor(calibratedRed: 1, green: 0.55, blue: 0.1, alpha: 1)
        beacon.colorBlendFactor = 1
        beacon.blendMode = .add
        beacon.position = CGPoint(x: -4, y: 36.2)
        body.addChild(beacon)
        beacon.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.35), .fadeAlpha(to: 1, duration: 0.35)])))

        sprayEmitter.particleTexture = Textures.flake
        sprayEmitter.particleBirthRate = 0
        sprayEmitter.particleLifetime = 0.7
        sprayEmitter.particleLifetimeRange = 0.3
        sprayEmitter.particleSpeed = 70
        sprayEmitter.particleSpeedRange = 35
        sprayEmitter.emissionAngleRange = 0.6
        sprayEmitter.yAcceleration = -260
        sprayEmitter.particleScale = 0.12
        sprayEmitter.particleScaleRange = 0.07
        sprayEmitter.particleAlpha = 0.95
        sprayEmitter.particleAlphaSpeed = -0.8
        sprayEmitter.particleColor = .white
        sprayEmitter.particleColorBlendFactor = 1
        sprayEmitter.position = CGPoint(x: 31, y: 9)
        sprayEmitter.zPosition = 1
        addChild(sprayEmitter)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    func attachSpray(to scene: SKScene) {
        sprayEmitter.targetNode = scene
    }

    /// Moves the groomer and returns the x-range it plows this frame.
    func update(dt: CGFloat, width: CGFloat, obstacleX: CGFloat?) -> ClosedRange<CGFloat> {
        if pause > 0 {
            pause -= dt
        } else {
            position.x += direction * driveSpeed * dt
            let half = Groomer.size.width / 2
            var turn = false
            if direction > 0 && position.x > width - half - 6 { turn = true }
            if direction < 0 && position.x < half + 6 { turn = true }
            if let ox = obstacleX {
                let ahead = (ox - position.x) * direction
                if ahead > 0 && ahead < 62 { turn = true }
            }
            if turn {
                direction = -direction
                body.xScale = direction
                pause = 0.8
            }
            frameClock += dt
            if frameClock > 0.09 {
                frameClock = 0
                frameIndex ^= 1
                body.texture = frames[frameIndex]
            }
        }
        sprayEmitter.position = CGPoint(x: 31 * direction, y: 9)
        sprayEmitter.emissionAngle = direction > 0 ? .pi * 0.3 : .pi * 0.7
        let front = position.x + direction * 32
        let back = position.x - direction * 28
        return min(front, back)...max(front, back)
    }

    func spray(amount: CGFloat) {
        sprayEmitter.particleBirthRate = (amount > 0.4 && pause <= 0) ? 90 : 0
    }

    // MARK: Drawing (faces right; flipped with xScale)

    private static func makeTexture(phase: Int) -> SKTexture {
        let scale: CGFloat = 2
        let img = renderCGImage(width: Int(size.width * scale), height: Int(size.height * scale)) { ctx in
            ctx.scaleBy(x: scale, y: scale)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            // Tracks
            ctx.fillShape(roundedRect(CGRect(x: 5, y: 0.8, width: 48, height: 12.4), 6.2), rgb(0x24262B))
            ctx.setFillColor(rgb(0x45494F))
            for i in 0..<10 {
                let x = 7 + CGFloat(i) * 4.8 + (phase == 1 ? 2.4 : 0)
                if x < 50 {
                    ctx.fill(CGRect(x: x, y: 0.8, width: 2, height: 1.3))
                    ctx.fill(CGRect(x: x, y: 11.9, width: 2, height: 1.3))
                }
            }
            for i in 0..<5 {
                let c = pt(11 + CGFloat(i) * 9, 7)
                ctx.fillCircle(c, 3.7, rgb(0x8A9099))
                ctx.fillCircle(c, 1.5, rgb(0x4A4F57))
                let a = CGFloat(phase) * .pi / 4 + CGFloat(i)
                ctx.strokeShape(polyline([pt(c.x + 2.6 * cos(a), c.y + 2.6 * sin(a)), pt(c.x - 2.6 * cos(a), c.y - 2.6 * sin(a))]), rgb(0x5C626B), 0.6)
            }

            // Exhaust
            ctx.fillShape(roundedRect(CGRect(x: 10.5, y: 22, width: 2.4, height: 7.5), 1), rgb(0x3B3E44))

            // Body
            let bodyPath = polygon([pt(7, 13), pt(7, 23.5), pt(17, 23.5), pt(21, 34.5), pt(41, 34.5), pt(45, 23.5), pt(53, 23.5), pt(55, 13)])
            ctx.fillShape(bodyPath, top: rgb(0xFFD54A), bottom: rgb(0xF2B705))
            ctx.strokeShape(bodyPath, rgb(0xB8860B), 0.8)
            ctx.setFillColor(rgb(0x2B2B2B))
            ctx.fill(CGRect(x: 7, y: 13, width: 48, height: 2.2))
            // hazard stripes on the bumper
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 46, y: 16, width: 8.4, height: 5))
            ctx.setFillColor(rgb(0x2B2B2B))
            for x in stride(from: CGFloat(42), through: 56, by: 3) {
                ctx.fillShape(polygon([pt(x, 16), pt(x + 1.5, 16), pt(x + 4.5, 21), pt(x + 3, 21)]), rgb(0x2B2B2B))
            }
            ctx.restoreGState()

            // Cab window
            let win = polygon([pt(23, 24.5), pt(25.6, 32), pt(36.8, 32), pt(39.4, 24.5)])
            ctx.fillShape(win, top: rgb(0xCDEFFF), bottom: rgb(0x7CC4EA))
            ctx.strokeShape(win, rgb(0x3E4752), 0.7)
            ctx.strokeShape(polyline([pt(31.2, 24.5), pt(31.2, 32)]), rgb(0x3E4752), 0.6)
            ctx.strokeShape(polyline([pt(26.4, 26), pt(27.8, 30.5)]), rgb(0xFFFFFF, 0.8), 0.7)

            // Headlight and beacon base
            ctx.fillCircle(pt(53.4, 20.2), 1.4, rgb(0xFFF6C8))
            ctx.fillShape(roundedRect(CGRect(x: 29.5, y: 34.3, width: 5, height: 1.8), 0.6), rgb(0x3B3E44))
            ctx.fillShape(roundedRect(CGRect(x: 30.3, y: 35.6, width: 3.4, height: 2.4), 1), rgb(0xFF8F1F))

            // Blade arm + curved blade
            ctx.strokeShape(polyline([pt(53.5, 15.5), pt(60.5, 13)]), rgb(0x555B63), 2.2)
            let blade = CGMutablePath()
            blade.move(to: pt(59, 0.6))
            blade.addLine(to: pt(64.5, 0.6))
            blade.addQuadCurve(to: pt(67, 21.5), control: pt(70.5, 9))
            blade.addLine(to: pt(61.6, 22.5))
            blade.addQuadCurve(to: pt(59, 0.6), control: pt(64, 10))
            blade.closeSubpath()
            ctx.fillShape(blade, top: rgb(0xE3E7ED), bottom: rgb(0xA9B0BA))
            ctx.strokeShape(blade, rgb(0x6E7681), 0.8)
        }
        let tex = img.map { SKTexture(cgImage: $0) } ?? SKTexture()
        tex.filteringMode = .linear
        return tex
    }
}
