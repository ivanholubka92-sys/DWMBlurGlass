import AppKit
import CoreGraphics

/// Draws the snowman with Core Graphics.
///
/// Snowman space: origin at the feet (bottom centre), y up, 1 unit ≈ 1 pt at
/// medium size. The body is ~78 units tall; hats add up to ~20 more.
enum SnowmanRenderer {
    static let bottomC = CGPoint(x: 0, y: 20), bottomR: CGFloat = 20
    static let midC = CGPoint(x: 0, y: 47), midR: CGFloat = 14.5
    static let headC = CGPoint(x: 0, y: 67), headR: CGFloat = 10.5

    enum Focus { case full, head }

    /// Region (snowman units, already including the size factor) that a thumbnail should show.
    static func focusRect(_ focus: Focus, outfit: Outfit) -> CGRect {
        switch focus {
        case .full:
            return CGRect(x: -42, y: -4, width: 84, height: 124)
        case .head:
            let k = outfit.size.factor
            return CGRect(x: -24 * k, y: 52 * k, width: 48 * k, height: 50 * k)
        }
    }

    static func draw(_ o: Outfit, in ctx: CGContext, feet: CGPoint, scale: CGFloat, blink: Bool = false, shadow: Bool = true) {
        ctx.saveGState()
        ctx.translateBy(x: feet.x, y: feet.y)
        let k = scale * o.size.factor
        ctx.scaleBy(x: k, y: k)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if shadow {
            ctx.setFillColor(rgb(0x1B2A44, 0.16))
            ctx.fillEllipse(in: CGRect(x: -21, y: -3, width: 42, height: 6))
        }
        drawArms(ctx)
        drawBall(ctx, bottomC, bottomR, o.snow)
        drawBall(ctx, midC, midR, o.snow)
        drawSweater(ctx, o.sweater)
        drawButtons(ctx, o.buttons)
        drawBall(ctx, headC, headR, o.snow)
        drawBowTie(ctx, o.bowTie, withScarf: o.scarf != .off)
        drawScarf(ctx, o.scarf)
        drawEyes(ctx, o.eyes, blink: blink)
        drawMouth(ctx)
        drawMustache(ctx, o.mustache)
        drawNose(ctx, o.nose)
        drawGlasses(ctx, o.glasses)
        drawHat(ctx, o.hat)
        ctx.restoreGState()
    }

    /// Lazily drawn, resolution independent image (for SwiftUI thumbnails).
    static func thumbnail(_ o: Outfit, focus: Focus = .full, size: CGSize, blink: Bool = false) -> NSImage {
        let f = focusRect(focus, outfit: o)
        return NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let s = min(rect.width / f.width, rect.height / f.height)
            let feet = CGPoint(x: rect.midX - f.midX * s, y: rect.midY - f.midY * s)
            SnowmanRenderer.draw(o, in: ctx, feet: feet, scale: s, blink: blink)
            return true
        }
    }

    // MARK: Body

    private static func snowColors(_ c: SnowColor) -> (CGColor, CGColor) {
        switch c {
        case .white: return (rgb(0xF2F6FC), rgb(0xBFCDE2))
        case .icy: return (rgb(0xDDF0FF), rgb(0x8FB8E0))
        case .pink: return (rgb(0xFFE4EF), rgb(0xE2A0BE))
        case .lemon: return (rgb(0xFFF7D6), rgb(0xE0CB80))
        }
    }

    private static func drawBall(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ color: SnowColor) {
        let (base, shade) = snowColors(color)
        let rect = circleRect(c, r)
        ctx.saveGState()
        ctx.addEllipse(in: rect)
        ctx.clip()
        if let g = makeGradient([rgb(0xFFFFFF), base, shade], [0, 0.5, 1]) {
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: c.x - r * 0.35, y: c.y + r * 0.4), startRadius: 0,
                                   endCenter: c, endRadius: r * 1.08, options: [.drawsAfterEndLocation])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(rgb(0x7F96B6, 0.45))
        ctx.setLineWidth(0.6)
        ctx.strokeEllipse(in: rect)
    }

    private static func drawArms(_ ctx: CGContext) {
        let wood = rgb(0x6B4423)
        for s in [CGFloat(-1), CGFloat(1)] {
            let p = CGMutablePath()
            p.move(to: pt(9 * s, 50)); p.addLine(to: pt(28 * s, 61.5))
            p.move(to: pt(20.5 * s, 57)); p.addLine(to: pt(22 * s, 63.5))
            p.move(to: pt(25 * s, 59.6)); p.addLine(to: pt(31 * s, 60.2))
            p.move(to: pt(28 * s, 61.5)); p.addLine(to: pt(30 * s, 64.5))
            ctx.strokeShape(p, wood, 1.7)
        }
    }

    private static func drawSweater(_ ctx: CGContext, _ s: SweaterStyle) {
        let main: CGColor, accent: CGColor
        switch s {
        case .off: return
        case .red: main = rgb(0xC62833); accent = rgb(0xF4E9DA)
        case .green: main = rgb(0x2E8B57); accent = rgb(0xF4E9DA)
        case .nordic: main = rgb(0x24427A); accent = rgb(0xF5F5F5)
        }
        let rect = circleRect(midC, midR + 0.4)
        ctx.saveGState()
        ctx.addEllipse(in: rect)
        ctx.clip()
        ctx.setFillColor(main)
        ctx.fill(rect)
        // rib hem
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: -20, y: 32, width: 40, height: 4.5))
        ctx.setStrokeColor(main)
        ctx.setLineWidth(0.5)
        for x in stride(from: CGFloat(-14), through: 14, by: 2.2) {
            ctx.move(to: pt(x, 32)); ctx.addLine(to: pt(x, 36.5))
        }
        ctx.strokePath()
        switch s {
        case .nordic:
            var zig: [CGPoint] = []
            var up = false
            for x in stride(from: CGFloat(-16), through: 16, by: 2.4) { zig.append(pt(x, up ? 49.5 : 46.5)); up.toggle() }
            ctx.strokeShape(polyline(zig), accent, 1.2)
            for x in stride(from: CGFloat(-12), through: 12, by: 4) {
                ctx.fillCircle(pt(x, 53.5), 0.8, accent)
                ctx.fillCircle(pt(x + 2, 41.5), 0.8, accent)
            }
        default:
            ctx.setFillColor(accent)
            ctx.fill(CGRect(x: -20, y: 44.5, width: 40, height: 1.8))
            ctx.fill(CGRect(x: -20, y: 49.5, width: 40, height: 1.8))
        }
        // shading so it still reads as round
        if let g = makeGradient([rgb(0xFFFFFF, 0.22), rgb(0x000000, 0), rgb(0x000000, 0.28)], [0, 0.55, 1]) {
            ctx.drawRadialGradient(g, startCenter: pt(-5, 52), startRadius: 0, endCenter: midC, endRadius: midR * 1.1, options: [.drawsAfterEndLocation])
        }
        ctx.restoreGState()
    }

    private static func drawButtons(_ ctx: CGContext, _ b: CoatButtons) {
        let spots = [pt(0, 54), pt(0, 47.5), pt(0, 41)]
        switch b {
        case .off: return
        case .coal:
            for p in spots { ctx.fillCircle(p, 1.45, rgb(0x23252B)); ctx.fillCircle(pt(p.x - 0.45, p.y + 0.45), 0.4, rgb(0x6B7079)) }
        case .colorful:
            let cols = [rgb(0xE53935), rgb(0xFDD835), rgb(0x1E88E5)]
            for (i, p) in spots.enumerated() { ctx.fillCircle(p, 1.7, cols[i]); ctx.fillCircle(pt(p.x - 0.5, p.y + 0.5), 0.5, rgb(0xFFFFFF, 0.8)) }
        case .gold:
            for p in spots {
                ctx.fillCircle(p, 1.7, rgb(0xD4A017))
                ctx.strokeCircle(p, 1.1, rgb(0xFFE38A), 0.5)
            }
        }
    }

    private static func drawScarf(_ ctx: CGContext, _ s: ScarfStyle) {
        let colors: [CGColor]
        switch s {
        case .off: return
        case .red: colors = [rgb(0xD7263D)]
        case .blue: colors = [rgb(0x2D6CDF)]
        case .green: colors = [rgb(0x2E9E5B)]
        case .purple: colors = [rgb(0x7D4CDB)]
        case .yellow: colors = [rgb(0xF2C230)]
        case .striped: colors = [rgb(0xD7263D), rgb(0xF7F3EE)]
        case .rainbow: colors = [rgb(0xE53935), rgb(0xFB8C00), rgb(0xFDD835), rgb(0x43A047), rgb(0x1E88E5), rgb(0x8E24AA)]
        }
        let tail = CGMutablePath()
        tail.move(to: pt(4.5, 58.8))
        tail.addQuadCurve(to: pt(8.2, 44.2), control: pt(9.5, 52))
        tail.addLine(to: pt(12.8, 45.2))
        tail.addQuadCurve(to: pt(10.8, 58.2), control: pt(12.8, 52))
        tail.closeSubpath()
        let band = roundedRect(CGRect(x: -11.6, y: 56.4, width: 23.2, height: 6), 2.8)
        let all = CGMutablePath()
        all.addPath(tail)
        all.addPath(band)

        ctx.fillShape(all, colors[0])
        if colors.count > 1 {
            ctx.saveGState()
            ctx.addPath(all)
            ctx.clip()
            for (i, x) in stride(from: CGFloat(-40), through: 40, by: 2.6).enumerated() where i % colors.count != 0 || colors.count > 2 {
                let c = colors[i % colors.count]
                ctx.fillShape(polygon([pt(x, 40), pt(x + 2.6, 40), pt(x + 22.6, 66), pt(x + 20, 66)]), c)
            }
            ctx.restoreGState()
        }
        // knit texture + shading
        ctx.strokeShape(band, rgb(0x000000, 0.22), 0.6)
        ctx.strokeShape(tail, rgb(0x000000, 0.22), 0.6)
        ctx.setStrokeColor(rgb(0x000000, 0.12))
        ctx.setLineWidth(0.4)
        for x in stride(from: CGFloat(-9), through: 9, by: 3) {
            ctx.move(to: pt(x, 57.2)); ctx.addLine(to: pt(x, 61.6))
        }
        ctx.strokePath()
        // fringe
        ctx.setStrokeColor(colors[colors.count > 1 ? 1 : 0])
        ctx.setLineWidth(0.7)
        for i in 0..<4 {
            let x = 8.8 + CGFloat(i) * 1.2
            ctx.move(to: pt(x, 44.6 + CGFloat(i) * 0.25)); ctx.addLine(to: pt(x - 0.2, 42.2 + CGFloat(i) * 0.25))
        }
        ctx.strokePath()
    }

    private static func drawBowTie(_ ctx: CGContext, _ b: BowTieStyle, withScarf: Bool) {
        let color: CGColor, knot: CGColor
        switch b {
        case .off: return
        case .red: color = rgb(0xD32F2F); knot = rgb(0x9A1F1F)
        case .black: color = rgb(0x1F2126); knot = rgb(0x000000)
        case .polka: color = rgb(0x1E63C8); knot = rgb(0x154A96)
        }
        let cy: CGFloat = withScarf ? 54.2 : 57.6
        ctx.fillShape(polygon([pt(0, cy), pt(-6.2, cy + 3.3), pt(-6.6, cy - 3.1)]), color)
        ctx.fillShape(polygon([pt(0, cy), pt(6.2, cy + 3.3), pt(6.6, cy - 3.1)]), color)
        if b == .polka {
            for p in [pt(-4, cy + 0.9), pt(-4.6, cy - 1.5), pt(4, cy + 0.9), pt(4.6, cy - 1.5)] { ctx.fillCircle(p, 0.6, rgb(0xFFFFFF)) }
        }
        ctx.fillShape(roundedRect(CGRect(x: -1.5, y: cy - 1.7, width: 3, height: 3.4), 1), knot)
    }

    // MARK: Face

    private static func drawEyes(_ ctx: CGContext, _ e: EyeStyle, blink: Bool) {
        let coal = rgb(0x1E2026)
        let eyes = [pt(-3.7, 70.2), pt(3.7, 70.2)]
        if blink {
            for p in eyes { ctx.strokeShape(polyline([pt(p.x - 1.7, p.y - 0.2), pt(p.x + 1.7, p.y - 0.2)]), coal, 0.9) }
            return
        }
        switch e {
        case .coal:
            for p in eyes {
                ctx.fillCircle(p, 1.55, coal)
                ctx.fillCircle(pt(p.x - 0.5, p.y + 0.5), 0.45, rgb(0xFFFFFF, 0.8))
            }
        case .googly:
            for (i, p) in eyes.enumerated() {
                ctx.fillCircle(p, 2.7, rgb(0xFFFFFF))
                ctx.strokeCircle(p, 2.7, coal, 0.5)
                ctx.fillCircle(pt(p.x + (i == 0 ? 0.9 : 0.5), p.y - 0.7), 1.3, coal)
            }
        case .happy:
            for p in eyes {
                ctx.strokeShape(polyline(arcPoints(pt(p.x, p.y - 1), 1.9, 0.15 * .pi, 0.85 * .pi)), coal, 0.95)
            }
        case .lashes:
            for (i, p) in eyes.enumerated() {
                ctx.fillCircle(p, 1.55, coal)
                ctx.fillCircle(pt(p.x - 0.5, p.y + 0.5), 0.45, rgb(0xFFFFFF, 0.8))
                let s: CGFloat = i == 0 ? -1 : 1
                let lashes = CGMutablePath()
                lashes.move(to: pt(p.x + 1.1 * s, p.y + 1.1)); lashes.addLine(to: pt(p.x + 2.3 * s, p.y + 2.1))
                lashes.move(to: pt(p.x + 0.3 * s, p.y + 1.5)); lashes.addLine(to: pt(p.x + 0.9 * s, p.y + 2.8))
                lashes.move(to: pt(p.x + 1.5 * s, p.y + 0.4)); lashes.addLine(to: pt(p.x + 2.8 * s, p.y + 0.9))
                ctx.strokeShape(lashes, coal, 0.55)
            }
        }
    }

    private static func drawMouth(_ ctx: CGContext) {
        let coal = rgb(0x1E2026)
        for a in stride(from: CGFloat(215), through: 325, by: 27.5) {
            let r = a * .pi / 180
            ctx.fillCircle(pt(0.4 + 5.2 * cos(r), 67.6 + 5.2 * sin(r)), 0.72, coal)
        }
    }

    private static func drawNose(_ ctx: CGContext, _ n: NoseStyle) {
        switch n {
        case .carrot, .longCarrot:
            let len: CGFloat = n == .longCarrot ? 16 : 9.5
            let p = CGMutablePath()
            p.move(to: pt(0.2, 68.9))
            p.addQuadCurve(to: pt(len, 67.0), control: pt(len * 0.5, 68.4))
            p.addQuadCurve(to: pt(0.2, 65.9), control: pt(len * 0.5, 66.1))
            p.closeSubpath()
            ctx.fillShape(p, rgb(0xF28C28))
            ctx.strokeShape(p, rgb(0xC9661A, 0.6), 0.4)
            let marks = CGMutablePath()
            for f in [CGFloat(0.3), 0.55] {
                let x = len * f
                marks.move(to: pt(x, 68.2 - f)); marks.addLine(to: pt(x + 0.9, 67.5 - f * 0.5))
            }
            ctx.strokeShape(marks, rgb(0xC9661A), 0.45)
        case .redBall:
            ctx.fillCircle(pt(1.4, 67.4), 2.5, rgb(0xE0262E))
            ctx.fillCircle(pt(0.7, 68.2), 0.8, rgb(0xFFFFFF, 0.75))
        case .coal:
            ctx.fillCircle(pt(0.9, 67.4), 1.7, rgb(0x2A2C33))
            ctx.fillCircle(pt(0.4, 67.9), 0.5, rgb(0xFFFFFF, 0.6))
        }
    }

    private static func drawMustache(_ ctx: CGContext, _ m: MustacheStyle) {
        let hair = rgb(0x4A2E1A)
        switch m {
        case .off: return
        case .handlebar:
            for s in [CGFloat(-1), CGFloat(1)] {
                let p = CGMutablePath()
                p.move(to: pt(0.3, 65.6))
                p.addQuadCurve(to: pt(5.6 * s + 0.3, 65.4), control: pt(3 * s, 64.2))
                p.addQuadCurve(to: pt(6.4 * s + 0.3, 67.6), control: pt(7.4 * s, 65.8))
                ctx.strokeShape(p, hair, 1.5)
            }
        case .chevron:
            ctx.fillShape(polygon([pt(-5, 64.4), pt(-1, 66.1), pt(0.4, 65.8), pt(1.8, 66.1), pt(5.8, 64.4),
                                   pt(5.3, 65.8), pt(0.4, 67.3), pt(-4.5, 65.8)]), hair)
        case .curly:
            for s in [CGFloat(-1), CGFloat(1)] {
                let p = CGMutablePath()
                p.move(to: pt(0.4, 65.7))
                p.addQuadCurve(to: pt(4.8 * s + 0.4, 65.2), control: pt(2.5 * s, 64.4))
                p.addLines(between: arcPoints(pt(5.2 * s + 0.4, 66.2), 1.1, -CGFloat.pi / 2, s > 0 ? 1.4 * CGFloat.pi : -2.4 * CGFloat.pi, steps: 14))
                ctx.strokeShape(p, hair, 1.2)
            }
        }
    }

    private static func drawGlasses(_ ctx: CGContext, _ g: GlassesStyle) {
        let frame = rgb(0x1A1A1E)
        let l = pt(-3.8, 70.2), r = pt(3.8, 70.2)
        switch g {
        case .off: return
        case .round:
            ctx.fillCircle(l, 3.1, rgb(0xBFE6FF, 0.25))
            ctx.fillCircle(r, 3.1, rgb(0xBFE6FF, 0.25))
            ctx.strokeCircle(l, 3.1, frame, 0.75)
            ctx.strokeCircle(r, 3.1, frame, 0.75)
            ctx.strokeShape(polyline(arcPoints(pt(0, 70.0), 0.9, 0.2 * .pi, 0.8 * .pi, steps: 6)), frame, 0.7)
            ctx.strokeShape(polyline([pt(-6.9, 70.6), pt(-9.6, 71.6)]), frame, 0.7)
            ctx.strokeShape(polyline([pt(6.9, 70.6), pt(9.6, 71.6)]), frame, 0.7)
        case .shades:
            let left = roundedRect(CGRect(x: -7.6, y: 67.9, width: 6.6, height: 4.4), 1.8)
            let right = roundedRect(CGRect(x: 1.0, y: 67.9, width: 6.6, height: 4.4), 1.8)
            ctx.fillShape(left, top: rgb(0x3A3F4A), bottom: rgb(0x0B0C10))
            ctx.fillShape(right, top: rgb(0x3A3F4A), bottom: rgb(0x0B0C10))
            ctx.strokeShape(polyline([pt(-1.0, 71.2), pt(1.0, 71.2)]), frame, 0.9)
            ctx.strokeShape(polyline([pt(-7.4, 71.5), pt(-10, 72)]), frame, 0.8)
            ctx.strokeShape(polyline([pt(7.4, 71.5), pt(10, 72)]), frame, 0.8)
            ctx.strokeShape(polyline([pt(-6.3, 71.3), pt(-4.6, 71.6)]), rgb(0xFFFFFF, 0.55), 0.5)
            ctx.strokeShape(polyline([pt(2.3, 71.3), pt(4.0, 71.6)]), rgb(0xFFFFFF, 0.55), 0.5)
        case .heart:
            for c in [l, r] { ctx.fillShape(heart(c, 3.3), rgb(0xFF4F8B, 0.85)) }
            ctx.strokeShape(polyline([pt(-0.9, 71.0), pt(0.9, 71.0)]), rgb(0xD81B60), 0.8)
            ctx.strokeShape(polyline([pt(-7.2, 71.2), pt(-9.8, 71.9)]), rgb(0xD81B60), 0.7)
            ctx.strokeShape(polyline([pt(7.2, 71.2), pt(9.8, 71.9)]), rgb(0xD81B60), 0.7)
        }
    }

    private static func heart(_ c: CGPoint, _ s: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.addEllipse(in: circleRect(pt(c.x - s * 0.48, c.y + s * 0.25), s * 0.52))
        p.addEllipse(in: circleRect(pt(c.x + s * 0.48, c.y + s * 0.25), s * 0.52))
        p.addPath(polygon([pt(c.x - s * 0.98, c.y + s * 0.12), pt(c.x + s * 0.98, c.y + s * 0.12), pt(c.x, c.y - s * 0.95)]))
        return p
    }

    // MARK: Hats

    private static func drawHat(_ ctx: CGContext, _ h: HatStyle) {
        switch h {
        case .off: return
        case .topHat: topHat(ctx)
        case .bobble: bobbleHat(ctx)
        case .crown: crown(ctx)
        case .cowboy: cowboyHat(ctx)
        case .party: partyHat(ctx)
        case .earmuffs: earmuffs(ctx)
        case .viking: viking(ctx)
        case .santa: santaHat(ctx)
        case .elf: elfHat(ctx)
        case .antlers: antlers(ctx)
        case .headphones: headphones(ctx)
        case .pirate: pirateHat(ctx)
        }
    }

    private static func topHat(_ ctx: CGContext) {
        let crown = roundedRect(CGRect(x: -8.5, y: 76, width: 17, height: 18.5), 1.2)
        ctx.fillShape(crown, top: rgb(0x2B2D33), bottom: rgb(0x101114))
        ctx.setFillColor(rgb(0xB3202A))
        ctx.fill(CGRect(x: -8.5, y: 77.4, width: 17, height: 3.2))
        ctx.strokeShape(polyline([pt(-6, 82), pt(-6, 92.5)]), rgb(0xFFFFFF, 0.14), 1.2)
        ctx.fillShape(roundedRect(CGRect(x: -14.5, y: 74.8, width: 29, height: 3), 1.5), rgb(0x16171B))
    }

    private static func bobbleHat(_ ctx: CGContext) {
        let dome = CGMutablePath()
        dome.addLines(between: arcPoints(pt(0, 74.5), 11.2, 0, .pi).map { pt($0.x, 74.5 + ($0.y - 74.5) * 1.15) })
        dome.closeSubpath()
        ctx.fillShape(dome, top: rgb(0x3F8EE8), bottom: rgb(0x1F5FB8))
        ctx.saveGState()
        ctx.addPath(dome)
        ctx.clip()
        ctx.setFillColor(rgb(0xFFFFFF, 0.9))
        ctx.fill(CGRect(x: -12, y: 80.5, width: 24, height: 2.2))
        ctx.fill(CGRect(x: -12, y: 85, width: 24, height: 1.6))
        ctx.restoreGState()
        ctx.fillShape(roundedRect(CGRect(x: -12, y: 72.4, width: 24, height: 4.6), 2.3), rgb(0x1A4F9C))
        ctx.setStrokeColor(rgb(0xFFFFFF, 0.25))
        ctx.setLineWidth(0.5)
        for x in stride(from: CGFloat(-10), through: 10, by: 2) { ctx.move(to: pt(x, 72.8)); ctx.addLine(to: pt(x, 76.6)) }
        ctx.strokePath()
        ctx.fillCircle(pt(0, 88.8), 4.2, rgb(0xF4F6FA))
        ctx.fillCircle(pt(-1.2, 90), 1.6, rgb(0xFFFFFF))
    }

    private static func crown(_ ctx: CGContext) {
        let pts = [pt(-9.5, 75), pt(9.5, 75), pt(10.5, 86), pt(6.5, 80.5), pt(3.5, 88), pt(0, 81), pt(-3.5, 88),
                   pt(-6.5, 80.5), pt(-10.5, 86)]
        let shape = polygon(pts)
        ctx.fillShape(shape, top: rgb(0xFFE066), bottom: rgb(0xD49B0B))
        ctx.strokeShape(shape, rgb(0xA87400), 0.6)
        for p in [pt(10.5, 86), pt(3.5, 88), pt(-3.5, 88), pt(-10.5, 86)] { ctx.fillCircle(p, 1.2, rgb(0xFFF3B0)) }
        ctx.fillCircle(pt(0, 77.8), 1.6, rgb(0xE0263A))
        ctx.fillCircle(pt(-5.5, 77.8), 1.1, rgb(0x2D7BE0))
        ctx.fillCircle(pt(5.5, 77.8), 1.1, rgb(0x2EB872))
    }

    private static func cowboyHat(_ ctx: CGContext) {
        let crown = CGMutablePath()
        crown.move(to: pt(-9, 77))
        crown.addLine(to: pt(-8.3, 87.5))
        crown.addQuadCurve(to: pt(0, 87.2), control: pt(-4.5, 91.5))
        crown.addQuadCurve(to: pt(8.3, 87.5), control: pt(4.5, 91.5))
        crown.addLine(to: pt(9, 77))
        crown.closeSubpath()
        ctx.fillShape(crown, top: rgb(0xB07A45), bottom: rgb(0x7E5228))
        ctx.setFillColor(rgb(0x4A2E15))
        ctx.fill(CGRect(x: -9, y: 77.2, width: 18, height: 2.6))
        let brim = CGMutablePath()
        brim.move(to: pt(-18.5, 80.5))
        brim.addQuadCurve(to: pt(18.5, 80.5), control: pt(0, 70.5))
        brim.addQuadCurve(to: pt(-18.5, 80.5), control: pt(0, 77.2))
        brim.closeSubpath()
        ctx.fillShape(brim, top: rgb(0xA06C3A), bottom: rgb(0x6E4520))
        ctx.strokeShape(brim, rgb(0x4A2E15, 0.6), 0.5)
    }

    private static func partyHat(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 75)
        ctx.rotate(by: -0.18)
        let cone = polygon([pt(-8, 0), pt(8, 0), pt(0, 21)])
        ctx.fillShape(cone, rgb(0xFF5FA2))
        ctx.saveGState()
        ctx.addPath(cone)
        ctx.clip()
        let cols = [rgb(0xFFD23F), rgb(0x3BCEAC)]
        for (i, y) in stride(from: CGFloat(-4), through: 24, by: 5).enumerated() {
            ctx.fillShape(polygon([pt(-12, y), pt(12, y + 4), pt(12, y + 6.2), pt(-12, y + 2.2)]), cols[i % 2])
        }
        ctx.restoreGState()
        ctx.fillCircle(pt(0, 21.5), 2.6, rgb(0xFFD23F))
        ctx.fillCircle(pt(-0.8, 22.3), 0.9, rgb(0xFFFFFF, 0.8))
        ctx.restoreGState()
    }

    private static func earmuffs(_ ctx: CGContext) {
        ctx.strokeShape(polyline(arcPoints(headC, 12, 0.1 * .pi, 0.9 * .pi)), rgb(0xB8BEC9), 2.0)
        for s in [CGFloat(-1), CGFloat(1)] {
            let c = pt(11.2 * s, 68.5)
            ctx.fillCircle(c, 4.4, rgb(0xE85D9A))
            for a in stride(from: CGFloat(0), to: 2 * .pi, by: .pi / 4) {
                ctx.fillCircle(pt(c.x + 3.6 * cos(a), c.y + 3.6 * sin(a)), 1.5, rgb(0xF27DB0))
            }
            ctx.fillCircle(pt(c.x - 1, c.y + 1.2), 1.4, rgb(0xFFB3D3))
        }
    }

    private static func viking(_ ctx: CGContext) {
        let horn = CGMutablePath()
        horn.move(to: pt(8.5, 77.5))
        horn.addQuadCurve(to: pt(17.5, 93.5), control: pt(19.5, 80))
        horn.addQuadCurve(to: pt(10, 82.5), control: pt(14.5, 83.5))
        horn.closeSubpath()
        for h in [horn as CGPath, mirrored(horn)] {
            ctx.fillShape(h, top: rgb(0xFFF4D6), bottom: rgb(0xD9C49A))
            ctx.strokeShape(h, rgb(0x9E8A63, 0.7), 0.5)
        }
        let dome = CGMutablePath()
        dome.addLines(between: arcPoints(pt(0, 74.5), 11.5, 0, .pi).map { pt($0.x, 74.5 + ($0.y - 74.5) * 0.95) })
        dome.closeSubpath()
        ctx.fillShape(dome, top: rgb(0xC9CED6), bottom: rgb(0x7D8590))
        ctx.setFillColor(rgb(0x9C6B2F))
        ctx.fill(CGRect(x: -12, y: 73, width: 24, height: 3.6))
        ctx.fill(CGRect(x: -1.3, y: 76, width: 2.6, height: 9.5))
        for x in stride(from: CGFloat(-9), through: 9, by: 4.5) { ctx.fillCircle(pt(x, 74.8), 0.6, rgb(0xF1D38A)) }
    }

    private static func santaHat(_ ctx: CGContext) {
        let cone = CGMutablePath()
        cone.move(to: pt(-10.5, 76))
        cone.addQuadCurve(to: pt(4, 93), control: pt(-6, 93))
        cone.addQuadCurve(to: pt(15.5, 80.5), control: pt(12.5, 93.5))
        cone.addQuadCurve(to: pt(10.5, 76), control: pt(9.5, 85))
        cone.closeSubpath()
        ctx.fillShape(cone, top: rgb(0xE53935), bottom: rgb(0xB71C1C))
        ctx.fillShape(roundedRect(CGRect(x: -12.2, y: 72.2, width: 24.4, height: 5.4), 2.7), rgb(0xF7F7F7))
        ctx.fillCircle(pt(15.5, 80), 3.2, rgb(0xFAFAFA))
        ctx.fillCircle(pt(14.6, 81), 1.2, rgb(0xFFFFFF))
    }

    private static func elfHat(_ ctx: CGContext) {
        let cone = CGMutablePath()
        cone.move(to: pt(-10, 76.5))
        cone.addQuadCurve(to: pt(16.5, 96), control: pt(-3.5, 96))
        cone.addQuadCurve(to: pt(10, 76.5), control: pt(6.5, 86))
        cone.closeSubpath()
        ctx.fillShape(cone, top: rgb(0x43A047), bottom: rgb(0x1B5E20))
        let band = roundedRect(CGRect(x: -11.2, y: 73.4, width: 22.4, height: 4.2), 1.2)
        ctx.fillShape(band, rgb(0xC62828))
        ctx.saveGState()
        ctx.addPath(band)
        ctx.clip()
        for x in stride(from: CGFloat(-11), through: 11, by: 3.2) {
            ctx.fillShape(polygon([pt(x, 77.6), pt(x + 3.2, 77.6), pt(x + 1.6, 75.2)]), rgb(0xFFFFFF))
        }
        ctx.restoreGState()
        ctx.fillCircle(pt(16.6, 96), 2.2, rgb(0xFDD835))
        ctx.strokeShape(polyline([pt(15.6, 95.5), pt(17.6, 95.5)]), rgb(0xB28704), 0.5)
    }

    private static func antlers(_ ctx: CGContext) {
        let brown = rgb(0x7A4A24)
        ctx.strokeShape(polyline(arcPoints(headC, 11, 0.12 * .pi, 0.88 * .pi)), rgb(0x8D5A2B), 1.6)
        let a = CGMutablePath()
        a.move(to: pt(5.5, 76)); a.addQuadCurve(to: pt(13, 92), control: pt(12, 82))
        a.move(to: pt(9.5, 82)); a.addLine(to: pt(16, 85))
        a.move(to: pt(11.6, 87)); a.addLine(to: pt(8.5, 92.5))
        a.move(to: pt(13, 92)); a.addLine(to: pt(17, 94.5))
        for path in [a as CGPath, mirrored(a)] { ctx.strokeShape(path, brown, 2.1) }
    }

    private static func headphones(_ ctx: CGContext) {
        ctx.strokeShape(polyline(arcPoints(headC, 12.6, 0.06 * .pi, 0.94 * .pi)), rgb(0x2C2F36), 2.4)
        ctx.strokeShape(polyline(arcPoints(headC, 12.6, 0.3 * .pi, 0.7 * .pi)), rgb(0x55E0C8), 1.0)
        for s in [CGFloat(-1), CGFloat(1)] {
            let cup = roundedRect(CGRect(x: s > 0 ? 9.6 : -15.4, y: 62.8, width: 5.8, height: 10), 2.6)
            ctx.fillShape(cup, top: rgb(0x34D1B6), bottom: rgb(0x1B8E7B))
            ctx.strokeShape(cup, rgb(0x15161A), 0.7)
        }
    }

    private static func pirateHat(_ ctx: CGContext) {
        let hat = CGMutablePath()
        hat.move(to: pt(-16.5, 77))
        hat.addQuadCurve(to: pt(16.5, 77), control: pt(0, 72))
        hat.addQuadCurve(to: pt(-16.5, 77), control: pt(0, 101))
        hat.closeSubpath()
        ctx.fillShape(hat, top: rgb(0x2A2C33), bottom: rgb(0x0E0F12))
        let trim = CGMutablePath()
        trim.move(to: pt(-15.2, 78))
        trim.addQuadCurve(to: pt(15.2, 78), control: pt(0, 98.4))
        ctx.strokeShape(trim, rgb(0xD4A017), 0.9)
        // skull & crossbones
        let bone = CGMutablePath()
        bone.move(to: pt(-3, 80.2)); bone.addLine(to: pt(3, 83.6))
        bone.move(to: pt(3, 80.2)); bone.addLine(to: pt(-3, 83.6))
        ctx.strokeShape(bone, rgb(0xF2F2F2), 0.9)
        ctx.fillCircle(pt(0, 85.4), 2.3, rgb(0xF2F2F2))
        ctx.fillCircle(pt(-0.8, 85.6), 0.55, rgb(0x0E0F12))
        ctx.fillCircle(pt(0.8, 85.6), 0.55, rgb(0x0E0F12))
    }
}
