import AppKit
import CoreGraphics
import ImageIO

// Small Core Graphics helpers shared by the snowman, the plow and the exporters.

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }

func polygon(_ pts: [CGPoint]) -> CGPath {
    let p = CGMutablePath()
    p.addLines(between: pts)
    p.closeSubpath()
    return p
}

func polyline(_ pts: [CGPoint]) -> CGPath {
    let p = CGMutablePath()
    p.addLines(between: pts)
    return p
}

/// Points along a circular arc from angle a0 to a1 (radians, y-up math convention).
func arcPoints(_ c: CGPoint, _ r: CGFloat, _ a0: CGFloat, _ a1: CGFloat, steps: Int = 18) -> [CGPoint] {
    (0...steps).map { i in
        let a = a0 + (a1 - a0) * CGFloat(i) / CGFloat(steps)
        return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
    }
}

func roundedRect(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    let rad = max(0, min(radius, r.width / 2 - 0.01, r.height / 2 - 0.01))
    return CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)
}

func mirrored(_ path: CGPath) -> CGPath {
    var t = CGAffineTransform(scaleX: -1, y: 1)
    return path.copy(using: &t) ?? path
}

func circleRect(_ c: CGPoint, _ r: CGFloat) -> CGRect {
    CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
}

let sRGBSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

func makeGradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient? {
    CGGradient(colorsSpace: sRGBSpace, colors: colors as CFArray, locations: locations)
}

extension CGContext {
    func fillCircle(_ c: CGPoint, _ r: CGFloat, _ color: CGColor) {
        setFillColor(color)
        fillEllipse(in: circleRect(c, r))
    }

    func strokeCircle(_ c: CGPoint, _ r: CGFloat, _ color: CGColor, _ width: CGFloat) {
        setStrokeColor(color)
        setLineWidth(width)
        strokeEllipse(in: circleRect(c, r))
    }

    func fillShape(_ path: CGPath, _ color: CGColor) {
        addPath(path)
        setFillColor(color)
        fillPath()
    }

    func strokeShape(_ path: CGPath, _ color: CGColor, _ width: CGFloat) {
        addPath(path)
        setStrokeColor(color)
        setLineWidth(width)
        strokePath()
    }

    /// Fills `path` with a soft vertical gradient (top → bottom).
    func fillShape(_ path: CGPath, top: CGColor, bottom: CGColor) {
        let box = path.boundingBoxOfPath
        guard let g = makeGradient([top, bottom], [0, 1]) else { fillShape(path, top); return }
        saveGState()
        addPath(path)
        clip()
        drawLinearGradient(g, start: CGPoint(x: box.midX, y: box.maxY), end: CGPoint(x: box.midX, y: box.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }
}

/// Renders into an offscreen RGBA bitmap (y-up coordinates, origin bottom-left).
func renderCGImage(width: Int, height: Int, _ body: (CGContext) -> Void) -> CGImage? {
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: sRGBSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    body(ctx)
    return ctx.makeImage()
}

@discardableResult
func writePNG(_ image: CGImage, to url: URL) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(dest, image, nil)
    return CGImageDestinationFinalize(dest)
}

/// Tiny deterministic random generator (for repeatable decorations).
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
    }
    mutating func range(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}
