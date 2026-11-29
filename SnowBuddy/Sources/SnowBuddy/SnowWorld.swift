import AppKit
import SpriteKit
import QuartzCore

enum SnowHost: Equatable {
    case window(CGWindowID)
    case ground
}

/// One transparent, click-through overlay per screen.
@MainActor
final class Overlay {
    let screen: NSScreen
    let frame: CGRect
    let window: NSWindow
    let view: SKView
    let scene: SnowScene

    init(screen: NSScreen, withGroomer: Bool) {
        self.screen = screen
        frame = screen.frame
        window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isMovable = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        view = SKView(frame: NSRect(origin: .zero, size: frame.size))
        view.allowsTransparency = true
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true

        scene = SnowScene(size: frame.size, withGroomer: withGroomer)
        scene.dockBase = Overlay.dockBase(of: screen)
        window.contentView = view
        view.presentScene(scene)
        window.setFrame(frame, display: false)
        window.orderFrontRegardless()
    }

    /// Height of the Dock at the bottom of the screen (0 when hidden or on a side).
    static func dockBase(of screen: NSScreen) -> CGFloat {
        let h = screen.visibleFrame.minY - screen.frame.minY
        return h > 6 ? h : 0
    }

    func close() {
        view.presentScene(nil)
        window.orderOut(nil)
        window.close()
    }
}

/// Owns window tracking, snow caps, overlays, and answers "where can the snowman stand?".
@MainActor
final class SnowWorld: NSObject {
    struct Cap {
        var frame: CGRect
        var height: CGFloat
        let seed: CGFloat
    }

    /// A visible stretch of a window's top edge (global coordinates).
    struct Segment {
        let id: CGWindowID
        let x0: CGFloat
        let x1: CGFloat
        let y: CGFloat
        let height: CGFloat
        let seed: CGFloat
    }

    static let maxCap: CGFloat = 13
    private static let edgeInset: CGFloat = 10

    let tracker = WindowTracker()
    private(set) var caps: [CGWindowID: Cap] = [:]
    private(set) var segments: [Segment] = []
    private(set) var overlays: [Overlay] = []
    weak var snowman: SnowmanController?

    private var timer: Timer?
    private var suppressShakeUntil: CFTimeInterval = 0

    func start() {
        buildOverlays()
        refresh()
        let t = Timer(timeInterval: 0.2, target: self, selector: #selector(refreshTimer), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceChanged),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    // MARK: Overlays

    private func buildOverlays() {
        overlays.forEach { $0.close() }
        overlays = []
        let screens = NSScreen.screens
        let dockScreen = screens.first { Overlay.dockBase(of: $0) > 0 } ?? screens.first
        for screen in screens {
            overlays.append(Overlay(screen: screen, withGroomer: screen == dockScreen))
        }
        applyPrefs()
    }

    func applyPrefs() {
        for o in overlays {
            o.scene.snowing = Prefs.snowing
            o.scene.intensity = Prefs.intensity.factor
            o.scene.showGroomer = Prefs.showPlow
        }
    }

    @objc private func screensChanged() {
        buildOverlays()
        refresh()
    }

    @objc private func spaceChanged() {
        // Every window "disappears" when switching Spaces; don't dump snow everywhere.
        suppressShakeUntil = CACurrentMediaTime() + 1.0
    }

    // MARK: Refresh (every 0.2 s)

    @objc private func refreshTimer() { refresh() }

    func refresh() {
        tracker.refresh()
        let windows = tracker.windows
        let canShake = CACurrentMediaTime() > suppressShakeUntil
        let growth: CGFloat = Prefs.snowing ? 0.2 * 0.2 * Prefs.intensity.factor : 0

        var seen = Set<CGWindowID>()
        for w in windows {
            seen.insert(w.id)
            if var cap = caps[w.id] {
                let moved = abs(cap.frame.minX - w.frame.minX) > 1 || abs(cap.frame.maxY - w.frame.maxY) > 1
                    || abs(cap.frame.width - w.frame.width) > 1
                if moved {
                    if canShake && cap.height > 1.2 { shakeOff(frame: cap.frame, height: cap.height, seed: cap.seed) }
                    cap.height = 0
                    cap.frame = w.frame
                } else {
                    cap.height = min(Self.maxCap, cap.height + growth * CGFloat.random(in: 0.7...1.3))
                }
                caps[w.id] = cap
            } else {
                caps[w.id] = Cap(frame: w.frame, height: 0, seed: CGFloat.random(in: 0...100))
            }
        }
        for (id, cap) in caps where !seen.contains(id) {
            if canShake && cap.height > 1.2 { shakeOff(frame: cap.frame, height: cap.height, seed: cap.seed) }
            caps[id] = nil
        }

        segments = computeSegments(windows)

        let groundX = snowman?.groundFeetX
        for o in overlays {
            let origin = o.frame.origin
            let local = segments.compactMap { s -> Segment? in
                guard s.x1 > o.frame.minX, s.x0 < o.frame.maxX, s.y >= o.frame.minY, s.y <= o.frame.maxY else { return nil }
                return Segment(id: s.id, x0: s.x0 - origin.x, x1: s.x1 - origin.x, y: s.y - origin.y, height: s.height, seed: s.seed)
            }
            o.scene.updateCaps(local)
            o.scene.dockBase = Overlay.dockBase(of: o.screen)
            if let gx = groundX, gx >= o.frame.minX, gx <= o.frame.maxX {
                o.scene.obstacleX = gx - origin.x
            } else {
                o.scene.obstacleX = nil
            }
        }
    }

    /// Visible parts of every window's top edge, taking windows in front into account.
    private func computeSegments(_ windows: [TrackedWindow]) -> [Segment] {
        var result: [Segment] = []
        for (i, w) in windows.enumerated() {
            let top = w.frame.maxY
            var spans: [(CGFloat, CGFloat)] = [(w.frame.minX + Self.edgeInset, w.frame.maxX - Self.edgeInset)]
            for j in 0..<i {
                let f = windows[j].frame
                if f.minY <= top + Self.maxCap && f.maxY >= top - 2 {
                    spans = subtract(spans, f.minX - 2, f.maxX + 2)
                    if spans.isEmpty { break }
                }
            }
            let cap = caps[w.id]
            for (a, b) in spans where b - a > 8 {
                result.append(Segment(id: w.id, x0: a, x1: b, y: top, height: cap?.height ?? 0, seed: cap?.seed ?? 0))
            }
        }
        return result
    }

    private func subtract(_ spans: [(CGFloat, CGFloat)], _ a: CGFloat, _ b: CGFloat) -> [(CGFloat, CGFloat)] {
        var out: [(CGFloat, CGFloat)] = []
        for (s, e) in spans {
            if b <= s || a >= e { out.append((s, e)); continue }
            if a > s { out.append((s, a)) }
            if b < e { out.append((b, e)) }
        }
        return out
    }

    private func shakeOff(frame: CGRect, height: CGFloat, seed: CGFloat) {
        for o in overlays where o.frame.intersects(frame.insetBy(dx: 0, dy: -20)) {
            let y = frame.maxY - o.frame.minY
            o.scene.shakeOff(x0: frame.minX + Self.edgeInset - o.frame.minX,
                             x1: frame.maxX - Self.edgeInset - o.frame.minX,
                             y: y, height: height, seed: seed)
        }
    }

    func shakeOffEverything() {
        for (id, cap) in caps where cap.height > 0.5 {
            shakeOff(frame: cap.frame, height: cap.height, seed: cap.seed)
            caps[id]?.height = 0
        }
        overlays.forEach { $0.scene.clearDrift() }
        refresh()
    }

    // MARK: Queries for the snowman

    func hasWindow(_ id: CGWindowID) -> Bool { tracker.window(id) != nil }

    private func overlay(at x: CGFloat, nearY y: CGFloat? = nil) -> Overlay? {
        let candidates = overlays.filter { x >= $0.frame.minX && x < $0.frame.maxX }
        if let y = y, let hit = candidates.first(where: { y >= $0.frame.minY && y < $0.frame.maxY }) { return hit }
        return candidates.first ?? overlays.first
    }

    private var groundOverlay: Overlay? {
        overlays.first { Overlay.dockBase(of: $0.screen) > 0 } ?? overlays.first
    }

    func groundY(atGlobalX x: CGFloat) -> CGFloat {
        guard let o = overlay(at: x) else { return 0 }
        return o.frame.minY + o.scene.surfaceHeight(atLocalX: x - o.frame.minX)
    }

    func clampGroundX(_ x: CGFloat) -> CGFloat {
        guard let o = overlay(at: x) else { return x }
        return min(max(x, o.frame.minX + 30), o.frame.maxX - 30)
    }

    private func capTop(_ s: Segment) -> CGFloat {
        s.y + (caps[s.id]?.height ?? 0) * 0.75
    }

    /// Room for the snowman above a window top (it must not disappear behind the menu bar).
    private func hasHeadroom(_ s: Segment) -> Bool {
        guard let o = overlay(at: (s.x0 + s.x1) / 2, nearY: s.y) else { return false }
        return s.y + 95 <= o.screen.visibleFrame.maxY
    }

    /// Where the snowman's feet go for a given host/offset, or nil if that spot is gone.
    func perchPoint(host: SnowHost, offset: CGFloat) -> CGPoint? {
        switch host {
        case .window(let id):
            guard let w = tracker.window(id) else { return nil }
            let x = w.frame.minX + offset
            guard let seg = segments.first(where: { $0.id == id && x >= $0.x0 - 6 && x <= $0.x1 + 6 }) else { return nil }
            return CGPoint(x: x, y: capTop(seg))
        case .ground:
            let x = clampGroundX(offset)
            return CGPoint(x: x, y: groundY(atGlobalX: x))
        }
    }

    func randomPerch(excluding host: SnowHost?) -> (SnowHost, CGFloat)? {
        let candidates = segments.filter { s in
            s.x1 - s.x0 >= 70 && host != .window(s.id) && hasHeadroom(s)
        }
        if !candidates.isEmpty && (host == .ground || Double.random(in: 0...1) < 0.8),
           let s = candidates.randomElement(), let w = tracker.window(s.id) {
            let x = CGFloat.random(in: (s.x0 + 25)...(s.x1 - 25))
            return (.window(s.id), x - w.frame.minX)
        }
        if host == .ground && candidates.isEmpty { return nil }
        guard let o = groundOverlay else { return nil }
        return (.ground, CGFloat.random(in: (o.frame.minX + 60)...(o.frame.maxX - 60)))
    }

    /// Another spot on the same window / stretch of ground.
    func randomSpot(on host: SnowHost, near x: CGFloat) -> (SnowHost, CGFloat)? {
        switch host {
        case .window(let id):
            guard let w = tracker.window(id),
                  let s = segments.filter({ $0.id == id && $0.x1 - $0.x0 >= 70 }).randomElement() else { return nil }
            return (host, CGFloat.random(in: (s.x0 + 25)...(s.x1 - 25)) - w.frame.minX)
        case .ground:
            let nx = clampGroundX(x + CGFloat.random(in: -320...320))
            return abs(nx - x) > 40 ? (.ground, nx) : nil
        }
    }

    /// Highest surface at or below point `p` (for falling).
    func landing(below p: CGPoint) -> (host: SnowHost, offset: CGFloat, y: CGFloat) {
        var best: (host: SnowHost, offset: CGFloat, y: CGFloat)?
        for s in segments where p.x >= s.x0 && p.x <= s.x1 {
            let top = capTop(s)
            if top <= p.y + 1, top > (best?.y ?? -.infinity), let w = tracker.window(s.id), hasHeadroom(s) {
                best = (.window(s.id), p.x - w.frame.minX, top)
            }
        }
        let gx = clampGroundX(p.x)
        let gy = groundY(atGlobalX: gx)
        if let b = best, b.y > gy { return b }
        return (.ground, gx, gy)
    }

    /// A window top close to where the user dropped the snowman.
    func nearestPerch(to p: CGPoint) -> (host: SnowHost, offset: CGFloat, y: CGFloat)? {
        var best: (host: SnowHost, offset: CGFloat, y: CGFloat)?
        var bestDist = CGFloat.infinity
        for s in segments where p.x >= s.x0 - 10 && p.x <= s.x1 + 10 {
            let top = capTop(s)
            let dy = top - p.y
            guard dy > -70, dy < 45, abs(dy) < bestDist, let w = tracker.window(s.id) else { continue }
            let x = min(max(p.x, s.x0 + 8), s.x1 - 8)
            best = (.window(s.id), x - w.frame.minX, top)
            bestDist = abs(dy)
        }
        return best
    }

    func topCenterSpawnPoint() -> CGPoint {
        let f = (groundOverlay?.screen.visibleFrame) ?? CGRect(x: 0, y: 0, width: 1200, height: 800)
        return CGPoint(x: f.midX + CGFloat.random(in: -200...200), y: f.maxY - 140)
    }
}
