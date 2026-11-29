import AppKit
import QuartzCore

/// Small borderless panel that holds only the snowman: the rest of the screen stays click-through.
final class SnowmanPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class SnowmanView: NSView {
    static let feetInset: CGFloat = 8

    weak var controller: SnowmanController?
    var outfit = Outfit() { didSet { needsDisplay = true } }
    var blink = false
    var tilt: CGFloat = 0
    var squash: CGFloat = 1

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.saveGState()
        ctx.translateBy(x: bounds.midX, y: Self.feetInset)
        ctx.rotate(by: tilt)
        ctx.scaleBy(x: 2 - squash, y: squash)
        SnowmanRenderer.draw(outfit, in: ctx, feet: .zero, scale: 1, blink: blink)
        ctx.restoreGState()
    }

    /// Only the snowman's own shape is clickable.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        let k = outfit.size.factor
        let x = (p.x - bounds.midX) / k
        let y = (p.y - Self.feetInset) / k
        func inside(_ c: CGPoint, _ r: CGFloat) -> Bool { hypot(x - c.x, y - c.y) <= r }
        let body = inside(SnowmanRenderer.bottomC, SnowmanRenderer.bottomR + 2)
            || inside(SnowmanRenderer.midC, SnowmanRenderer.midR + 2)
            || inside(SnowmanRenderer.headC, SnowmanRenderer.headR + 3)
        let hat = abs(x) < 17 && y > 70 && y < 98
        return (body || hat) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount >= 2 {
            controller?.doubleClicked()
        } else {
            controller?.beginDrag()
        }
    }

    override func mouseDragged(with event: NSEvent) { controller?.dragged() }
    override func mouseUp(with event: NSEvent) { controller?.endDrag() }

    override func resetCursorRects() {
        addCursorRect(NSRect(x: bounds.midX - 22, y: Self.feetInset, width: 44, height: 92), cursor: .openHand)
    }
}

/// Behaviour: stands on a window (or the drift), follows it, hops/slides around, blinks, can be dragged.
@MainActor
final class SnowmanController: NSObject {
    static let canvas = CGSize(width: 120, height: 142)

    private enum Mode { case standing, moving, dragging, falling }

    private struct Move {
        var from: CGPoint
        var host: SnowHost
        var offset: CGFloat
        var duration: Double
        var elapsed: Double = 0
        var hop: Bool
        var height: CGFloat
    }

    let panel: SnowmanPanel
    let view: SnowmanView
    private unowned let world: SnowWorld
    private let onDoubleClick: () -> Void

    private var host: SnowHost = .ground
    private var offset: CGFloat = 0
    private var feet: CGPoint = .zero
    private var mode: Mode = .falling
    private var move: Move?
    private var vy: CGFloat = 0
    private var clock: Double = 0
    private var nextTrip: Double = 12
    private var nextBlink: Double = 2.5
    private var blinkUntil: Double = 0
    private var landPhase: CGFloat = 1
    private var lean: CGFloat = 0
    private var lastTick: CFTimeInterval = CACurrentMediaTime()
    private var timer: Timer?
    private var dragMouse: CGPoint = .zero
    private var dragFeet: CGPoint = .zero
    private var dragMoved = false

    init(world: SnowWorld, onDoubleClick: @escaping () -> Void) {
        self.world = world
        self.onDoubleClick = onDoubleClick
        panel = SnowmanPanel(contentRect: NSRect(origin: .zero, size: Self.canvas),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        view = SnowmanView(frame: NSRect(origin: .zero, size: Self.canvas))
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = view
        view.controller = self
        view.outfit = OutfitStore.shared.outfit

        NotificationCenter.default.addObserver(self, selector: #selector(outfitChanged), name: .outfitChanged, object: nil)
    }

    func start() {
        dropIn()
        setVisible(Prefs.showSnowman)
        let t = Timer(timeInterval: 1.0 / 45, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Falls in from above onto a random window (or the drift).
    func dropIn() {
        move = nil
        if let t = world.randomPerch(excluding: nil), let p = world.perchPoint(host: t.0, offset: t.1) {
            let top = world.topCenterSpawnPoint().y
            feet = CGPoint(x: p.x, y: max(p.y + 1, min(p.y + 260, top)))
        } else {
            feet = world.topCenterSpawnPoint()
        }
        vy = 0
        mode = .falling
        place()
    }

    func setVisible(_ visible: Bool) {
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    /// Global x of the feet when standing on the drift (used by the plow).
    var groundFeetX: CGFloat? {
        guard panel.isVisible, host == .ground, mode == .standing || mode == .falling else { return nil }
        return feet.x
    }

    @objc private func outfitChanged() {
        view.outfit = OutfitStore.shared.outfit
    }

    // MARK: Tick

    @objc private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, now - lastTick)
        lastTick = now
        clock += dt
        guard panel.isVisible else { return }

        switch mode {
        case .standing: stand(dt)
        case .moving: moveStep(dt)
        case .falling: fall(dt)
        case .dragging: break
        }
        animate(dt)
        place()
    }

    private func stand(_ dt: Double) {
        guard let p = world.perchPoint(host: host, offset: offset) else {
            if case .window(let id) = host, world.hasWindow(id) {
                startTrip(force: true)          // something covered our spot: hop away
            } else {
                mode = .falling; vy = 0          // window closed / minimized: fall
            }
            return
        }
        let k = CGFloat(min(1, dt * 14))
        feet.x += (p.x - feet.x) * k
        feet.y += (p.y - feet.y) * k
        lean *= 0.9
        if clock >= nextTrip { startTrip(force: false) }
    }

    private func startTrip(force: Bool) {
        nextTrip = clock + Double.random(in: 14...32)
        var target: (SnowHost, CGFloat)?
        if !force && Double.random(in: 0...1) < 0.3 {
            target = world.randomSpot(on: host, near: feet.x)
        }
        if target == nil { target = world.randomPerch(excluding: host) }
        guard let target, let p = world.perchPoint(host: target.0, offset: target.1) else {
            if force { mode = .falling; vy = 0 }
            return
        }
        let (h, off) = target
        let dist = hypot(p.x - feet.x, p.y - feet.y)
        let hop = h != host && !(abs(p.y - feet.y) < 6 && dist < 600)
        let duration = hop ? min(1.6, 0.6 + Double(dist) / 1600) : min(3.0, 0.5 + Double(dist) / 350)
        let height = hop ? 40 + min(140, dist * 0.2) + max(0, p.y - feet.y) * 0.25 : 0
        move = Move(from: feet, host: h, offset: off, duration: duration, hop: hop, height: height)
        mode = .moving
    }

    private func moveStep(_ dt: Double) {
        guard var m = move else { mode = .standing; return }
        m.elapsed += dt
        let t = CGFloat(min(1, m.elapsed / m.duration))
        guard let p = world.perchPoint(host: m.host, offset: m.offset) else {
            move = nil; mode = .falling; vy = 0
            return
        }
        let dir: CGFloat = p.x >= m.from.x ? 1 : -1
        if m.hop {
            feet.x = m.from.x + (p.x - m.from.x) * t
            feet.y = m.from.y + (p.y - m.from.y) * t + m.height * 4 * t * (1 - t)
            lean = -dir * 0.22 * sin(.pi * t)
        } else {
            let e = t * t * (3 - 2 * t)
            feet.x = m.from.x + (p.x - m.from.x) * e
            feet.y = m.from.y + (p.y - m.from.y) * e
            lean = dir * 0.10 * sin(.pi * t)       // leans back while gliding
        }
        move = m
        if t >= 1 {
            host = m.host
            offset = m.offset
            move = nil
            mode = .standing
            if m.hop { landPhase = 0 }
        }
    }

    private func fall(_ dt: Double) {
        vy -= 1600 * CGFloat(dt)
        let ny = feet.y + vy * CGFloat(dt)
        let l = world.landing(below: CGPoint(x: feet.x, y: feet.y + 2))
        if ny <= l.y {
            feet.y = l.y
            host = l.host
            offset = l.offset
            if host == .ground { feet.x = l.offset }
            mode = .standing
            vy = 0
            landPhase = 0
            nextTrip = max(nextTrip, clock + 6)
        } else {
            feet.y = ny
        }
        lean *= 0.95
    }

    private func animate(_ dt: Double) {
        if clock >= nextBlink {
            blinkUntil = clock + 0.13
            nextBlink = clock + (Double.random(in: 0...1) < 0.2 ? 0.32 : Double.random(in: 2.5...6))
        }
        landPhase = min(1, landPhase + CGFloat(dt / 0.38))
        var squash = 1 - 0.18 * sin(.pi * landPhase) * (1 - landPhase * 0.5) + 0.012 * CGFloat(sin(clock * 2.6))
        if mode == .moving, move?.hop == true { squash = 1.05 }
        if mode == .falling { squash = 1.04 }
        let wobble = 0.035 * CGFloat(sin(clock * 1.7)) + 0.012 * CGFloat(sin(clock * 4.3))
        view.tilt = lean + wobble
        view.squash = squash
        view.blink = clock < blinkUntil
        view.needsDisplay = true
    }

    private func place() {
        let origin = NSPoint(x: (feet.x - Self.canvas.width / 2).rounded(),
                             y: (feet.y - SnowmanView.feetInset).rounded())
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
    }

    // MARK: Mouse

    func doubleClicked() {
        mode = .standing
        onDoubleClick()
    }

    func beginDrag() {
        move = nil
        mode = .dragging
        dragMouse = NSEvent.mouseLocation
        dragFeet = feet
        dragMoved = false
    }

    func dragged() {
        guard mode == .dragging else { return }
        let m = NSEvent.mouseLocation
        let nf = CGPoint(x: dragFeet.x + m.x - dragMouse.x, y: dragFeet.y + m.y - dragMouse.y)
        if hypot(m.x - dragMouse.x, m.y - dragMouse.y) > 3 { dragMoved = true }
        let vx = nf.x - feet.x
        lean = max(-0.4, min(0.4, lean * 0.7 + vx * 0.02))
        feet = nf
        place()
    }

    func endDrag() {
        guard mode == .dragging else { return }
        nextTrip = clock + Double.random(in: 20...40)
        guard dragMoved else { mode = .standing; return }
        if let snap = world.nearestPerch(to: feet) {
            if snap.y > feet.y {
                // dropped slightly below a window's top edge: hop up onto it
                move = Move(from: feet, host: snap.host, offset: snap.offset, duration: 0.28, hop: true, height: 18)
                mode = .moving
            } else {
                vy = 0
                mode = .falling
            }
        } else {
            vy = 0
            mode = .falling
        }
    }
}
