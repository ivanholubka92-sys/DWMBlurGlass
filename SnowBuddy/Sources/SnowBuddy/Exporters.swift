import AppKit
import CoreGraphics

/// “Send to a friend”: a winter postcard with the snowman, saved as PNG on the Desktop.
enum SnapshotExporter {
    enum ExportError: LocalizedError {
        case render, write
        var errorDescription: String? {
            switch self {
            case .render: return "The picture could not be rendered."
            case .write: return "The file could not be written to the Desktop."
            }
        }
    }

    static func saveToDesktop(_ outfit: Outfit) throws -> URL {
        guard let image = postcard(outfit) else { throw ExportError.render }
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Desktop")
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let url = desktop.appendingPathComponent("SnowBuddy \(formatter.string(from: Date())).png")
        guard writePNG(image, to: url) else { throw ExportError.write }
        return url
    }

    static func postcard(_ outfit: Outfit) -> CGImage? {
        let w: CGFloat = 600, h: CGFloat = 720, scale: CGFloat = 2
        return renderCGImage(width: Int(w * scale), height: Int(h * scale)) { ctx in
            ctx.scaleBy(x: scale, y: scale)
            // night sky
            if let sky = makeGradient([rgb(0x0E1A3A), rgb(0x2B4C7E), rgb(0x5F86B8)], [0, 0.6, 1]) {
                ctx.drawLinearGradient(sky, start: pt(0, h), end: pt(0, 0), options: [])
            }
            var rng = SeededRandom(seed: 2026)
            for _ in 0..<70 {
                ctx.fillCircle(pt(rng.range(0, w), rng.range(320, h)), rng.range(0.4, 1.3), rgb(0xFFFFFF, rng.range(0.3, 0.9)))
            }
            ctx.fillCircle(pt(495, 610), 34, rgb(0xFFF8E1, 0.95))
            // hills
            let back = CGMutablePath()
            back.move(to: pt(0, 230))
            back.addQuadCurve(to: pt(w, 250), control: pt(220, 320))
            back.addLine(to: pt(w, 0)); back.addLine(to: pt(0, 0)); back.closeSubpath()
            ctx.fillShape(back, top: rgb(0xC9D8EE), bottom: rgb(0x9DB4D6))
            let front = CGMutablePath()
            front.move(to: pt(0, 150))
            front.addQuadCurve(to: pt(w, 140), control: pt(300, 230))
            front.addLine(to: pt(w, 0)); front.addLine(to: pt(0, 0)); front.closeSubpath()
            ctx.fillShape(front, top: rgb(0xFFFFFF), bottom: rgb(0xD5E2F3))
            // snowman
            SnowmanRenderer.draw(outfit, in: ctx, feet: pt(300, 178), scale: 3.9)
            // falling snow in front
            for _ in 0..<120 {
                ctx.fillCircle(pt(rng.range(0, w), rng.range(0, h)), rng.range(1, 3.6), rgb(0xFFFFFF, rng.range(0.5, 0.95)))
            }
            // caption
            let nsctx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsctx
            let base = NSFont.systemFont(ofSize: 40, weight: .heavy)
            let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 40) } ?? base
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.shadowOffset = NSSize(width: 0, height: -2)
            shadow.shadowBlurRadius = 6
            NSAttributedString(string: "Looking sharp.", attributes: [.font: font, .foregroundColor: NSColor.white, .shadow: shadow])
                .draw(at: NSPoint(x: 34, y: 642))
            NSAttributedString(string: "Greetings from my SnowBuddy ❄︎", attributes: [
                .font: NSFont.systemFont(ofSize: 17, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.85), .shadow: shadow])
                .draw(at: NSPoint(x: 36, y: 614))
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

/// Renders the app icon (used by build.sh via `SnowBuddy --export-iconset <dir>`).
enum IconExporter {
    static func exportIconset(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sizes: [(String, Int)] = [
            ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
            ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
            ("icon_512x512", 512), ("icon_512x512@2x", 1024),
        ]
        var outfit = Outfit()
        outfit.hat = .bobble
        outfit.scarf = .red
        for (name, px) in sizes {
            guard let img = renderCGImage(width: px, height: px, { ctx in
                let s = CGFloat(px) / 1024
                ctx.scaleBy(x: s, y: s)
                let tile = roundedRect(CGRect(x: 100, y: 100, width: 824, height: 824), 185)
                ctx.saveGState()
                ctx.addPath(tile)
                ctx.clip()
                if let g = makeGradient([rgb(0x1D3B78), rgb(0x4F86D9)], [0, 1]) {
                    ctx.drawLinearGradient(g, start: pt(0, 924), end: pt(0, 100), options: [])
                }
                var rng = SeededRandom(seed: 7)
                for _ in 0..<40 {
                    ctx.fillCircle(pt(rng.range(100, 924), rng.range(300, 924)), rng.range(5, 13), rgb(0xFFFFFF, rng.range(0.4, 0.9)))
                }
                let hill = CGMutablePath()
                hill.move(to: pt(100, 260))
                hill.addQuadCurve(to: pt(924, 250), control: pt(512, 360))
                hill.addLine(to: pt(924, 100)); hill.addLine(to: pt(100, 100)); hill.closeSubpath()
                ctx.fillShape(hill, rgb(0xF4F8FF))
                SnowmanRenderer.draw(outfit, in: ctx, feet: pt(512, 250), scale: 6.6, shadow: false)
                ctx.restoreGState()
            }) else { continue }
            writePNG(img, to: dir.appendingPathComponent("\(name).png"))
        }
    }
}
