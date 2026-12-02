import Cocoa
import QuartzCore

// The mascot is Kiro's ghost, drawn procedurally every frame from the current mood and the
// time since that mood started. Everything lives in a 1-unit grid where the ghost is 72 wide,
// 74 tall and hovers just above the ground line at y = 86.

enum Mood: String { case idle, working, waiting, done }

enum EyeStyle { case normal, focused, happy }

struct Pose {
    var gx: CGFloat = 0, gy: CGFloat = 0                 // float offset (negative gy = higher)
    var tilt: CGFloat = 0                                // degrees, about the ghost's bottom centre
    var sx: CGFloat = 1, sy: CGFloat = 1                 // squash and stretch
    var eyeDX: CGFloat = 0, eyeDY: CGFloat = 0, blink: CGFloat = 1, eyes: EyeStyle = .normal
}

struct Scene {
    var mood: Mood
    var t: Double          // seconds since this mood started
    var title: String
    var subtitle: String
}

// MARK: - Geometry & palette

private enum G {
    static let width: CGFloat = 72, height: CGFloat = 74
    static let centerX: CGFloat = 53.5
    static let left: CGFloat = centerX - width / 2
    static let top: CGFloat = 8                          // top of the ghost at rest (its feet end at y = 82)
    static let ground: CGFloat = 86
    static let pivot = CGPoint(x: centerX, y: top + height)
    // Eyes are tall ovals, in the ghost's own coordinates.
    static let eyeX: [CGFloat] = [25, 47]
    static let eyeY: CGFloat = 30
    static let eyeW: CGFloat = 9, eyeH: CGFloat = 16
    // vertical units visible in the bar: -21 ... 89
    static let viewTop: CGFloat = -21, viewUnits: CGFloat = 110
}

private func rgb(_ v: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: alpha)
}

private enum C {
    static let ghost = rgb(0xFFFFFF)
    static let eye = rgb(0x1B1033)
    static let purple = rgb(0x9046FF)              // Kiro purple
    static let lavender = rgb(0xC4A8FF)
    static let glow = rgb(0x9046FF, alpha: 0.35)
    static let brick = rgb(0x7B3FE4)
    static let brickNew = rgb(0xD9C6FF)
    static let pole = rgb(0xFFFFFF)
    static let paper = rgb(0xF4F1EA)
    static let flagDark = rgb(0x7B5CC4)            // visible on the black Touch Bar
    static let spark: [CGColor] = [rgb(0xC4A8FF), rgb(0xFFFFFF)]
    static let confetti: [CGColor] = [rgb(0x9046FF), rgb(0xE86FA8), rgb(0xC4A8FF)]
}

// MARK: - Easing / helpers

private func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }
private func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp01((t - a) / (b - a)) }
private func power2Out(_ x: Double) -> Double { 1 - (1 - x) * (1 - x) }
private func power2InOut(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
private func power3In(_ x: Double) -> Double { x * x * x }
private func sineOut(_ x: Double) -> Double { sin(x * .pi / 2) }
private func lerp(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
private func rad(_ deg: CGFloat) -> CGFloat { deg * .pi / 180 }
private func fmod(_ a: Double, _ b: Double) -> Double { let r = a.truncatingRemainder(dividingBy: b); return r < 0 ? r + b : r }

/// Tiny deterministic RNG so particles look random but stay stable frame to frame.
private struct LCG {
    var s: UInt64
    init(_ seed: Int) { s = UInt64(truncatingIfNeeded: seed &* 2654435761 &+ 1013904223) | 1 }
    mutating func next() -> Double {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Double((s >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
    }
}

// MARK: - Poses per mood

/// A slow float, always on: the ghost never stands still.
private func hover(_ p: inout Pose, _ t: Double) {
    p.gy += CGFloat(2.5 * sin(t * 2 * .pi / 2.6))
}

private func blink(_ p: inout Pose, _ t: Double) {
    let bt = fmod(t, 3.7)
    if bt > 3.56 || (Int(t / 3.7) % 3 == 2 && bt > 3.30 && bt < 3.42) { p.blink = 0.15 }
}

// Idle: float and blink, look left and right, a little "boo" hop, then glide across the bar
// leaning into the movement. Then the same on the other side, gliding back.
private let glideDistance: CGFloat = 70
private let lookDuration = 3.2
private let glideDuration = 2.0
private let restBefore = 0.8
private let restAfter = 1.8
private let idleHalf = restBefore + lookDuration + glideDuration + restAfter
private let idleLoop = idleHalf * 2

private func idlePose(_ t: Double) -> Pose {
    var p = Pose()
    hover(&p, t)
    let lt = fmod(t, idleLoop)
    let goingBack = lt >= idleHalf
    let u = goingBack ? lt - idleHalf : lt
    let dir: CGFloat = goingBack ? -1 : 1
    let startX: CGFloat = goingBack ? glideDistance : 0
    p.gx = startX

    if u < restBefore {
        blink(&p, t)
        return p
    }
    let v = u - restBefore
    if v < lookDuration {
        // Look left, look right, settle, then hop.
        var k = 0.0
        if v < 1.0 { k = -power2Out(seg(v, 0, 0.35)) }
        else if v < 2.0 { k = lerp(-1, 1, power2InOut(seg(v, 1.0, 1.35))) }
        else { k = 1 - power2Out(seg(v, 2.0, 2.3)) }
        p.eyeDX = CGFloat(5 * k)
        p.tilt = CGFloat(3 * k)
        p.gx += CGFloat(3 * k)
        if v < 2.3 { blink(&p, t) }
        if v >= 2.5 && v < 2.7 {                                   // crouch, gathering
            let c = power3In(seg(v, 2.5, 2.7))
            p.sy = CGFloat(1 - 0.08 * c); p.sx = CGFloat(1 + 0.05 * c)
        } else if v >= 2.7 && v < 3.2 {                            // the hop
            let h = v < 2.95 ? sineOut(seg(v, 2.7, 2.95)) : 1 - power3In(seg(v, 2.95, 3.2))
            p.gy -= CGFloat(14 * h)
            p.sy = CGFloat(1 + 0.06 * h); p.sx = CGFloat(1 - 0.04 * h)
            p.eyeDY = CGFloat(-2 * h)
        }
        return p
    }
    let w = v - lookDuration
    if w < glideDuration {
        // Glide: ease across, lean into it, stretch a little when moving fastest.
        let prog = power2InOut(seg(w, 0, glideDuration - 0.2))
        p.gx += dir * (glideDistance * CGFloat(prog))
        let speed = sin(prog * .pi)
        p.tilt = dir * CGFloat(8 * speed)
        p.sx = CGFloat(1 + 0.04 * speed); p.sy = CGFloat(1 - 0.03 * speed)
        p.eyeDX = dir * 5
        blink(&p, t)
    } else {
        p.gx = startX + dir * glideDistance
        blink(&p, t)
    }
    return p
}

// Working: the ghost leans back, then pushes forward and a block lands on the wall.
private let castPeriod = 0.72
private let castImpact = 0.58

private func workingPose(_ t: Double) -> Pose {
    var p = Pose()
    let u = fmod(t, castPeriod)
    p.eyes = .focused
    p.eyeDX = 4
    p.gy = CGFloat(-2 * sin(t * 2 * .pi / 1.4))
    if u < 0.40 {                                            // wind up: lean back, stretch
        let k = power2InOut(seg(u, 0, 0.40))
        p.tilt = CGFloat(-5 * k); p.sy = CGFloat(1 + 0.04 * k); p.gy -= CGFloat(2 * k)
    } else if u < castImpact {                               // push forward
        let k = power3In(seg(u, 0.40, castImpact))
        p.tilt = CGFloat(lerp(-5, 8, k)); p.sy = CGFloat(lerp(1.04, 1, k)); p.gy += CGFloat(lerp(-2, 1, k))
    } else {                                                 // the block lands: squash, then settle
        let k = seg(u, castImpact, castPeriod)
        p.tilt = CGFloat(lerp(8, 0, power2Out(k)))
        p.sy = CGFloat(1 - 0.07 * (1 - k)); p.sx = CGFloat(1 + 0.04 * (1 - k))
    }
    return p
}

// Waiting: looks up at a question mark and bobs along with it.
private func waitingPose(_ t: Double) -> Pose {
    var p = Pose()
    hover(&p, t)
    blink(&p, t)
    p.eyeDY = -3
    p.eyeDX = 2
    let u = fmod(t, 1.6)
    var lift = 0.0                                                                // + = up
    if u < 0.14 { lift = power2Out(u / 0.14) }                                    // quick pop up
    else if u < 0.55 { lift = 1 }                                                 // hold
    else if u < 0.68 { lift = lerp(1, -0.45, power3In(seg(u, 0.55, 0.68))) }      // drop
    else if u < 0.84 { lift = lerp(-0.45, 0.15, power2Out(seg(u, 0.68, 0.84))) }  // bounce back up
    else if u < 0.96 { lift = lerp(0.15, 0, power2InOut(seg(u, 0.84, 0.96))) }    // settle
    p.gy -= CGFloat(5 * lift)
    p.sy = CGFloat(1 + 0.04 * lift)
    p.sx = CGFloat(1 - 0.02 * lift)
    p.tilt = CGFloat(4 * sin(max(0, (u - 0.16) / 0.39) * 2 * .pi)) * CGFloat(u < 0.55 ? 1 : 0)
    return p
}

// Done: three seconds of happy hopping with confetti, then the ghost waves a flag.
private let celebrateDuration = 3.0
private let hopCycle = 1.0           // two hops per cycle, leaning one way then the other
private let burstFrame = 0.125

private func hopPose(_ t: Double) -> Pose {
    var p = Pose()
    p.eyes = .happy
    let ph = fmod(t, hopCycle) / hopCycle
    let s = abs(sin(ph * 2 * .pi))              // 0 on the ground, 1 at the top of the hop
    let lean = sin(ph * 2 * .pi)
    let air = min(1, s * 3)                     // squash when close to the ground
    p.gy = CGFloat(-16 * s)
    p.tilt = CGFloat(-8 * (ph < 0.5 ? 1 : -1)) * CGFloat(s)
    p.sy = CGFloat(0.9 + 0.16 * air)
    p.sx = CGFloat(1.05 - 0.07 * air)
    p.gx = CGFloat(2 * lean)
    return p
}

// The flag is a sequence of drawn poses (edge-on, streaming right, streaming left, up-left),
// one per 80 ms. The first three (the flag rising) play once, then the loop repeats.
private let flagFrame = 0.08
private enum FlagShape { case limp, half, edge, right, left, leftHigh }
private struct FlagKey { let shape: FlagShape; let sway: CGFloat }
private let flagRise: [FlagKey] = [
    FlagKey(shape: .limp, sway: 0),
    FlagKey(shape: .half, sway: 0),
    FlagKey(shape: .edge, sway: -2),
]
private let flagLoop: [FlagKey] = [
    FlagKey(shape: .right, sway: -5),
    FlagKey(shape: .right, sway: -5),
    FlagKey(shape: .edge, sway: 0),
    FlagKey(shape: .edge, sway: 0),
    FlagKey(shape: .left, sway: 4),
    FlagKey(shape: .left, sway: 4),
    FlagKey(shape: .leftHigh, sway: 4),
    FlagKey(shape: .leftHigh, sway: 0),
    FlagKey(shape: .edge, sway: 0),
]

private func flagKey(_ tf: Double) -> FlagKey {
    let step = Int(tf / flagFrame)
    return step < flagRise.count ? flagRise[step] : flagLoop[(step - flagRise.count) % flagLoop.count]
}

private func flagPose(_ tf: Double) -> Pose {
    var p = Pose()
    hover(&p, tf)
    let k = flagKey(tf)
    p.eyes = .happy
    p.tilt = k.sway * 0.8                       // sways along with the flag
    return p
}

/// Flag cells for a pose as (column, row): column 0 is the pole, negative is left;
/// row 0 is level with the top of the pole and rows grow downwards.
private func flagCells(_ shape: FlagShape) -> [(Int, Int)] {
    var cells: [(Int, Int)] = []
    func column(_ c: Int, _ top: Int, _ bottom: Int, ragged: Bool = false) {
        guard bottom >= top else { return }
        for r in top...bottom where !(ragged && (r - top) % 2 == 1) { cells.append((c, r)) }
    }
    switch shape {
    case .limp:                                    // hanging down the pole
        column(1, 0, 4)
        column(2, 1, 5, ragged: true)
    case .half:                                    // lifting out to the right, still drooping
        for c in 1...5 { column(c, c / 2, c / 2 + 3, ragged: c == 5) }
    case .edge:                                    // turning through: a stub left, bulk right
        column(-1, 0, 3)
        for c in 1...4 { column(c, c / 3, 5 - c / 2, ragged: c == 4) }
    case .right:                                   // streaming right, sloping down to the tip
        for c in 1...7 { let top = max(0, (c - 2) / 2); column(c, top, top + 3, ragged: c == 7) }
    case .left:                                    // streaming left, the far end curling down
        for c in 1...6 {
            let top = c <= 4 ? 0 : c - 4
            let bottom = c <= 3 ? 3 : c
            column(-c, top, bottom, ragged: c == 6)
        }
    case .leftHigh:                                // whipped up-left, far end flicked up a row
        for c in 1...7 {
            let top = c >= 4 ? -1 : 0
            let bottom = c <= 3 ? 4 : 3
            column(-c, top, bottom, ragged: c == 7)
        }
    }
    return cells
}

/// How far up the view reaches: zooms out for the flag so the pole fits in the 30 pt bar.
private func viewTop(_ sc: Scene) -> CGFloat {
    guard sc.mood == .done else { return G.viewTop }
    let celebrateTop: CGFloat = -80     // room for the hop and the confetti
    if sc.t <= celebrateDuration { return celebrateTop }
    return CGFloat(lerp(Double(celebrateTop), -38, power2InOut(seg(sc.t - celebrateDuration, 0, 0.35))))
}

// MARK: - Renderer

enum Renderer {
    /// Draws the scene into `bounds` of a flipped view.
    static func draw(_ c: CGContext, bounds: CGRect, scene: Scene, compact: Bool) {
        let s0 = bounds.height / G.viewUnits
        let top = viewTop(scene)
        let s = bounds.height / (G.ground + 3 - top)
        let keepCentre = G.centerX * (s0 - s)       // zooming keeps the mascot centred where it was
        let x0: CGFloat = (compact ? bounds.minX + 2 + 10 * s0 : bounds.minX + 8 + 22 * s0) + keepCentre

        if !compact {
            drawText(scene, x: bounds.minX + 8 + 22 * s0 + 206 * s0 + 10, maxX: bounds.maxX - 6, bounds: bounds)
        }

        c.saveGState()
        c.clip(to: bounds)
        c.translateBy(x: x0, y: bounds.minY - top * s)
        c.scaleBy(x: s, y: s)
        drawStage(c, scene, compact: compact)
        c.restoreGState()
    }

    private static func drawStage(_ c: CGContext, _ sc: Scene, compact: Bool) {
        let t = sc.t
        switch sc.mood {
        case .idle:
            var p = idlePose(t)
            if compact { p.gx = 0 }
            drawGhost(c, p)

        case .waiting:
            drawGhost(c, waitingPose(t))
            drawBubble(c, t)

        case .working:
            if !compact { drawWall(c, t) }
            drawGhost(c, workingPose(t))
            drawSparks(c, t)
            drawTwinkles(c, t)

        case .done:
            drawConfetti(c, t)      // behind the ghost
            if t < celebrateDuration {
                drawGhost(c, hopPose(t))
            } else {
                let tf = t - celebrateDuration
                drawFlag(c, tf)
                drawGhost(c, flagPose(tf))
            }
        }
    }

    // MARK: Ghost

    /// The ghost's outline, in its own coordinates (0...72 by 0...74): a round head, straight
    /// sides and three rounded feet.
    private static func traceGhost(_ c: CGContext) {
        c.beginPath()
        c.move(to: CGPoint(x: 0, y: 38))
        c.addCurve(to: CGPoint(x: 36, y: 0), control1: CGPoint(x: 0, y: 17), control2: CGPoint(x: 16, y: 0))
        c.addCurve(to: CGPoint(x: 72, y: 38), control1: CGPoint(x: 56, y: 0), control2: CGPoint(x: 72, y: 17))
        c.addLine(to: CGPoint(x: 72, y: 66))
        c.addQuadCurve(to: CGPoint(x: 48, y: 66), control: CGPoint(x: 60, y: 82))
        c.addQuadCurve(to: CGPoint(x: 24, y: 66), control: CGPoint(x: 36, y: 82))
        c.addQuadCurve(to: CGPoint(x: 0, y: 66), control: CGPoint(x: 12, y: 82))
        c.closePath()
    }

    static func drawGhost(_ c: CGContext, _ p: Pose) {
        // Soft glow on the ground: smaller the higher the ghost floats.
        let lift = max(0, -p.gy)
        let glowW = max(20, 54 - lift * 1.2)
        c.saveGState()
        c.setFillColor(C.glow)
        c.fillEllipse(in: CGRect(x: G.centerX + p.gx - glowW / 2, y: G.ground - 3, width: glowW, height: 5))
        c.restoreGState()

        c.saveGState()
        c.translateBy(x: p.gx, y: p.gy)
        c.translateBy(x: G.pivot.x, y: G.pivot.y)
        c.rotate(by: rad(p.tilt))
        c.scaleBy(x: p.sx, y: p.sy)
        c.translateBy(x: -G.pivot.x, y: -G.pivot.y)
        c.translateBy(x: G.left, y: G.top)
        traceGhost(c)
        c.setFillColor(C.ghost)
        c.fillPath()
        drawEyes(c, p)
        c.restoreGState()
    }

    private static func drawEyes(_ c: CGContext, _ p: Pose) {
        c.setFillColor(C.eye)
        c.setStrokeColor(C.eye)
        for ex in G.eyeX {
            let x = ex + p.eyeDX, y = G.eyeY + p.eyeDY
            switch p.eyes {
            case .normal:
                let h = G.eyeH * p.blink
                c.fillEllipse(in: CGRect(x: x - G.eyeW / 2, y: y - h / 2, width: G.eyeW, height: h))
            case .focused:
                let h = 10 * p.blink
                c.fillEllipse(in: CGRect(x: x - G.eyeW / 2, y: y + 2 - h / 2, width: G.eyeW, height: h))
            case .happy:
                // A "^" for each eye.
                c.setLineWidth(4.5)
                c.setLineCap(.round)
                c.setLineJoin(.round)
                c.beginPath()
                c.move(to: CGPoint(x: x - 6, y: y + 3))
                c.addLine(to: CGPoint(x: x, y: y - 4))
                c.addLine(to: CGPoint(x: x + 6, y: y + 3))
                c.strokePath()
            }
        }
    }

    /// A four-pointed star.
    private static func drawStar(_ c: CGContext, x: CGFloat, y: CGFloat, r: CGFloat) {
        guard r > 0.5 else { return }
        let n = r * 0.28
        c.beginPath()
        c.move(to: CGPoint(x: x, y: y - r))
        c.addLine(to: CGPoint(x: x + n, y: y - n))
        c.addLine(to: CGPoint(x: x + r, y: y))
        c.addLine(to: CGPoint(x: x + n, y: y + n))
        c.addLine(to: CGPoint(x: x, y: y + r))
        c.addLine(to: CGPoint(x: x - n, y: y + n))
        c.addLine(to: CGPoint(x: x - r, y: y))
        c.addLine(to: CGPoint(x: x - n, y: y - n))
        c.closePath()
        c.fillPath()
    }

    // MARK: Props and effects

    /// Twinkling stars around the ghost while it works.
    private static func drawTwinkles(_ c: CGContext, _ t: Double) {
        let spots: [(CGFloat, CGFloat, Double)] = [(4, 14, 0), (106, 4, 1.7), (104, 54, 3.1), (6, 60, 4.4)]
        for (i, s) in spots.enumerated() {
            let k = abs(sin(t * 3.2 + s.2))
            c.setFillColor(C.spark[i % 2])
            drawStar(c, x: s.0, y: s.1, r: CGFloat(7 * k))
        }
    }

    /// Wall of blocks the ghost is building: one lands on every second push, then it starts over.
    private static func drawWall(_ c: CGContext, _ t: Double) {
        let strikes = t < castImpact ? 0 : Int((t - castImpact) / castPeriod) + 1
        let n = (strikes / 2) % 17
        for i in 0..<n {
            let row = i / 4, col = i % 4
            var y = G.ground - CGFloat(row + 1) * 8 + 1
            let x = 135 + CGFloat(col) * 13 + (row % 2 == 1 ? 6 : 0)
            var color = C.brick
            if i == n - 1 {
                let landed = castImpact + Double(2 * n - 1) * castPeriod
                let k = clamp01((t - landed) / 0.16)
                y -= CGFloat(14 * (1 - k) * (1 - k))
                if t - landed < 0.5 { color = C.brickNew }
            }
            c.setFillColor(color)
            c.fill(CGRect(x: x, y: y, width: 12, height: 7))
        }
    }

    private static func drawSparks(_ c: CGContext, _ t: Double) {
        guard t >= castImpact else { return }
        let k = Int((t - castImpact) / castPeriod)
        let age = t - (castImpact + Double(k) * castPeriod)
        guard age < 0.26 else { return }
        var rng = LCG(k)
        for i in 0..<6 {
            let ang = -Double.pi * (0.15 + 0.7 * rng.next())
            let v = 90 + 80 * rng.next()
            let x = 133 + cos(ang) * v * age
            let y = 52 + sin(ang) * v * age + 260 * age * age
            c.setFillColor(i % 2 == 0 ? C.lavender : C.paper)
            let sz: CGFloat = age < 0.15 ? 4 : 3
            c.fill(CGRect(x: (x / 2).rounded() * 2, y: (y / 2).rounded() * 2, width: sz, height: sz))
        }
    }

    /// A flagpole planted beside the ghost, with the flag as 6.5-unit checker cells (white and
    /// violet, since the Touch Bar is black).
    private static func drawFlag(_ c: CGContext, _ tf: Double) {
        let k = flagKey(tf)
        let g: CGFloat = 6.5
        let poleX: CGFloat = 112
        let poleTopY: CGFloat = -30
        for (col, row) in flagCells(k.shape) {
            c.setFillColor((row + col) % 2 == 0 ? C.paper : C.flagDark)
            c.fill(CGRect(x: poleX + CGFloat(col) * g, y: poleTopY + CGFloat(row) * g, width: g, height: g))
        }
        c.setFillColor(C.pole)
        c.fill(CGRect(x: poleX, y: poleTopY, width: g, height: G.ground - poleTopY))
    }

    // MARK: Celebration

    /// Confetti burst sprite: each frame is a fixed scatter of 12 px squares (pairs make the bars
    /// and diagonals) in a 235 px cell: a tight cluster that spreads, drifts down and thins out to
    /// one dot. The whole cell moves through the air with `burstY`. 0, 1 and 2 index `confetti`.
    private static let burstY: [CGFloat] = [-65, -72, -76, -70, -58, -42, -22, 0]
    private static let burstFrames: [[(CGFloat, CGFloat, Int)]] = [
        [(43, 39, 0), (55, 39, 0), (103, 44, 1), (91, 56, 1), (18, 72, 2), (18, 84, 2),
         (56, 72, 1), (56, 84, 1), (103, 86, 0), (91, 98, 0), (30, 109, 2), (42, 121, 2),
         (113, 119, 2), (101, 131, 2)],
        [(67, 20, 0), (79, 20, 0), (135, 20, 1), (147, 20, 1), (67, 46, 1), (79, 58, 1),
         (19, 51, 2), (31, 63, 2), (114, 85, 0), (126, 85, 0), (54, 109, 2), (66, 109, 2),
         (149, 121, 2), (161, 133, 2)],
        [(81, 21, 0), (69, 33, 0), (149, 32, 1), (161, 44, 1), (69, 65, 1), (81, 65, 1),
         (12, 78, 2), (24, 78, 2), (116, 86, 0), (128, 98, 0), (55, 109, 2), (43, 121, 2),
         (163, 127, 2), (163, 139, 2)],
        [(73, 26, 0), (73, 38, 0), (204, 34, 1), (204, 46, 1), (67, 66, 1), (55, 78, 1),
         (17, 92, 2), (140, 92, 0), (152, 92, 0), (37, 119, 2), (37, 131, 2),
         (198, 136, 2), (186, 148, 2)],
        [(70, 56, 0), (82, 68, 0), (204, 88, 1), (70, 109, 1), (17, 120, 2), (157, 127, 0),
         (32, 154, 2), (198, 172, 2), (186, 184, 2)],
        [(59, 99, 0), (189, 127, 1), (17, 193, 2), (177, 222, 2)],
        [(17, 149, 0), (147, 176, 1)],
        [(17, 203, 1)],
    ]

    private static func drawConfetti(_ c: CGContext, _ t: Double) {
        // Burst 1 fires one frame in; burst 2 (mirrored, from the left) fires six frames in.
        // Each repeats every 8 frames.
        let cycle = 8 * burstFrame
        let k: CGFloat = 0.42                      // reference px -> mascot units
        let cellW = 235 * k
        let sq = 12 * k
        for (delay, mirrored) in [(burstFrame, false), (6 * burstFrame, true)] {
            guard t >= delay else { continue }
            let n = floor((t - delay) / cycle)
            let start = delay + n * cycle
            guard start < celebrateDuration else { continue }
            let frame = Int((t - start) / burstFrame)
            guard frame < 8 else { continue }
            let cellX = mirrored ? G.centerX + 15 - cellW : G.centerX - 15
            let cellY: CGFloat = -40 + burstY[frame] * 0.6
            for (x, y, col) in burstFrames[frame] {
                let lx = mirrored ? cellW - x * k - sq : x * k      // scale(-1, 1) for burst 2
                c.setFillColor(C.confetti[col])
                c.fill(CGRect(x: cellX + lx, y: cellY + y * k, width: sq, height: sq))
            }
        }
    }

    /// Pixel "?" in Kiro purple, synced to the bob: it pops up and tips over, wobbles while the
    /// ghost is up, and lands with a little bounce.
    private static let questionGlyph = [
        ".###.",
        "#...#",
        "....#",
        "..##.",
        "..#..",
        ".....",
        "..#..",
    ]
    private static func drawBubble(_ c: CGContext, _ t: Double) {
        let u = fmod(t, 1.6)
        var hop = 0.0, tilt = 0.0
        if u < 0.16 { hop = sin(u / 0.16 * .pi / 2) }                                  // pop up
        else if u < 0.55 { hop = 1; tilt = 12 * sin((u - 0.16) / 0.39 * 2 * .pi) }    // wobble
        else if u < 0.7 { hop = 1 - power3In(seg(u, 0.55, 0.7)) * 1.25 }               // drop
        else if u < 0.86 { hop = lerp(-0.25, 0, power2Out(seg(u, 0.7, 0.86))) }       // bounce
        let px: CGFloat = 4
        let w = px * 5, h = px * 7
        let origin = CGPoint(x: 100, y: -12 - CGFloat(hop) * 5)
        c.saveGState()
        c.translateBy(x: origin.x + w / 2, y: origin.y + h)          // tip from the bottom dot
        c.rotate(by: rad(CGFloat(tilt)))
        c.translateBy(x: -w / 2, y: -h)
        c.setFillColor(C.lavender)
        var rects: [CGRect] = []
        for (r, row) in questionGlyph.enumerated() {
            for (col, ch) in row.enumerated() where ch == "#" {
                rects.append(CGRect(x: CGFloat(col) * px, y: CGFloat(r) * px, width: px, height: px))
            }
        }
        c.beginPath(); c.addRects(rects); c.fillPath()
        c.restoreGState()
    }
}
