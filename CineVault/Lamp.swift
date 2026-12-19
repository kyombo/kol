import SwiftUI
import UIKit

/// Colours for the sign-in lamp: the presets, saving the chosen colour, and a few helpers.
enum LampPalette {
    static let presets: [Color] = [
        Color(red: 245.0 / 255.0, green: 166.0 / 255.0, blue: 35.0 / 255.0),
        Color(red: 34.0 / 255.0, green: 211.0 / 255.0, blue: 238.0 / 255.0),
        Color(red: 34.0 / 255.0, green: 197.0 / 255.0, blue: 94.0 / 255.0),
        Color(red: 232.0 / 255.0, green: 232.0 / 255.0, blue: 236.0 / 255.0),
        Color(red: 236.0 / 255.0, green: 72.0 / 255.0, blue: 153.0 / 255.0)
    ]

    static let defaultStored = "245,166,35"

    static func comps(_ c: Color) -> (CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b)
    }

    /// "245,166,35" - how the colour is kept on the phone.
    static func stored(_ c: Color) -> String {
        let t = comps(c)
        let r = Int((t.0 * 255).rounded())
        let g = Int((t.1 * 255).rounded())
        let b = Int((t.2 * 255).rounded())
        return "\(r),\(g),\(b)"
    }

    static func color(from s: String) -> Color {
        let p = s.split(separator: ",").compactMap { Double($0) }
        if p.count == 3 {
            return Color(red: p[0] / 255.0, green: p[1] / 255.0, blue: p[2] / 255.0)
        }
        return presets[0]
    }

    static func same(_ a: Color, _ b: Color) -> Bool {
        return stored(a) == stored(b)
    }

    static func mix(_ a: Color, _ b: Color, _ t: Double) -> Color {
        let x = comps(a)
        let y = comps(b)
        let u = CGFloat(max(0.0, min(1.0, t)))
        let r = x.0 + (y.0 - x.0) * u
        let g = x.1 + (y.1 - x.1) * u
        let bl = x.2 + (y.2 - x.2) * u
        return Color(red: Double(r), green: Double(g), blue: Double(bl))
    }

    /// Dark text on a light colour, white text on a dark colour.
    static func textOn(_ c: Color) -> Color {
        let t = comps(c)
        let lum = 0.299 * t.0 + 0.587 * t.1 + 0.114 * t.2
        if lum > 0.5 {
            return Color(red: 18.0 / 255.0, green: 18.0 / 255.0, blue: 22.0 / 255.0)
        }
        return Color.white
    }
}

/// The movement of the lamp: the pull-string swings like a pendulum and can be dragged.
final class LampModel {
    var lightOn = true
    var glow: CGFloat = 1
    var ringAng: CGFloat = 0
    var ringVel: CGFloat = 2.8          // a little push so it is swinging when the screen opens
    var ringLen: CGFloat = 0
    var lenVel: CGFloat = 0
    var dragging = false
    var moved = false
    var gestureActive = false
    var startPt = CGPoint.zero
    var lastMoveT: Double = 0
    var lastT: Double = -1
    var firstT: Double = -1
    var clock: Double = 0

    var k: CGFloat = 1
    var R: CGFloat = 50
    let shadeAng: CGFloat = 57 * CGFloat.pi / 180
    var base = CGPoint.zero
    var knee = CGPoint.zero
    var tip = CGPoint.zero
    var origin = CGPoint.zero           // centre of the shade opening
    var anchor = CGPoint.zero           // where the string hangs from
    var ring = CGPoint.zero
    var restLen: CGFloat = 70

    /// A point of the shade (its own coordinates) -> the screen.
    func w(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
        let c = cos(shadeAng)
        let s = sin(shadeAng)
        return CGPoint(x: origin.x + lx * c - ly * s, y: origin.y + lx * s + ly * c)
    }

    func layout(_ s: CGSize) {
        let sc = min(s.height / 400.0, s.width / 440.0)
        k = sc
        let cx = s.width * 0.30
        let by = s.height - 70
        base = CGPoint(x: cx, y: by)
        knee = CGPoint(x: cx - 40 * k, y: by - 123 * k)
        tip = CGPoint(x: cx - 12 * k, y: by - 233 * k)
        R = 62 * k
        origin = CGPoint(x: tip.x + 0.95 * R * sin(shadeAng), y: tip.y - 0.95 * R * cos(shadeAng))
        anchor = w(0, R * 0.95)
        restLen = 92 * k
        if ringLen <= 0 { ringLen = restLen }
        ring = CGPoint(x: anchor.x + ringLen * sin(ringAng), y: anchor.y + ringLen * cos(ringAng))
    }

    func step(_ t: Double, size s: CGSize) {
        layout(s)
        if lastT < 0 {
            lastT = t
            firstT = t
        }
        let dt = CGFloat(min(0.05, t - lastT))
        lastT = t
        clock = t - firstT

        if !dragging && dt > 0 {
            let steps = 2
            let h = dt / CGFloat(steps)
            for _ in 0..<steps {
                let sway = 0.3 * sin(CGFloat(t) * 1.1)
                let angAcc = -24 * (restLen / max(ringLen, 20)) * sin(ringAng) - 0.7 * ringVel + sway
                ringVel += angAcc * h
                ringAng += ringVel * h
                let lenAcc = -180 * (ringLen - restLen) - 9 * lenVel
                lenVel += lenAcc * h
                ringLen += lenVel * h
            }
        }
        let target: CGFloat = lightOn ? 1 : 0
        glow += (target - glow) * min(1, dt * 9)
        ring = CGPoint(x: anchor.x + ringLen * sin(ringAng), y: anchor.y + ringLen * cos(ringAng))
    }

    func touchDown(_ p: CGPoint) {
        if hypot(p.x - ring.x, p.y - ring.y) < 30 {
            dragging = true
            moved = false
            startPt = p
            lastMoveT = CACurrentMediaTime()
            ringVel = 0
            lenVel = 0
        }
    }

    func touchMove(_ p: CGPoint) {
        guard dragging else { return }
        if hypot(p.x - startPt.x, p.y - startPt.y) > 5 { moved = true }
        let dx = p.x - anchor.x
        let dy = p.y - anchor.y
        var ang = atan2(dx, dy)
        ang = max(-1.45, min(1.45, ang))
        let d = hypot(dx, dy)
        let now = CACurrentMediaTime()
        let dtm = max(0.008, now - lastMoveT)
        lastMoveT = now
        ringVel = 0.6 * ringVel + 0.4 * (ang - ringAng) / CGFloat(dtm)
        ringAng = ang
        ringLen = min(max(d, restLen * 0.5), restLen * 1.8)
        lenVel = 0
    }

    /// Returns true when the light was switched.
    func touchUp() -> Bool {
        guard dragging else { return false }
        dragging = false
        var toggled = false
        if ringLen > restLen + 22 * k || !moved {
            lightOn.toggle()
            toggled = true
        }
        ringVel = max(-14, min(14, ringVel * 0.7))
        return toggled
    }
}

/// The lamp picture. Pull the ring (drag it down and let go) to switch the light.
struct LampScene: View {
    let accent: Color
    @State private var model = LampModel()

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { context, size in
                model.step(tl.date.timeIntervalSinceReferenceDate, size: size)
                draw(&context, size: size)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !model.gestureActive {
                        model.gestureActive = true
                        model.touchDown(v.startLocation)
                    }
                    model.touchMove(v.location)
                }
                .onEnded { _ in
                    model.gestureActive = false
                    if model.touchUp() {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
                }
        )
    }

    private func poly(_ pts: [CGPoint]) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        for q in pts.dropFirst() {
            p.addLine(to: q)
        }
        p.closeSubpath()
        return p
    }

    private func dot(_ ctx: inout GraphicsContext, _ p: CGPoint, _ r: CGFloat) {
        let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        let path = Path(ellipseIn: rect)
        ctx.fill(path, with: .color(accent))
        ctx.stroke(path, with: .color(LampPalette.mix(accent, Color.black, 0.45)), lineWidth: 1.2)
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize) {
        let m = model
        let k = m.k
        let glow = Double(m.glow)
        let full = CGRect(origin: CGPoint.zero, size: size)

        // background
        let top = Color(red: 17.0 / 255.0, green: 15.0 / 255.0, blue: 12.0 / 255.0)
        ctx.fill(Path(full), with: .linearGradient(Gradient(colors: [top, Theme.bg]),
                                                    startPoint: CGPoint(x: 0, y: 0),
                                                    endPoint: CGPoint(x: 0, y: size.height)))

        // soft light around the shade
        if glow > 0.01 {
            let r1 = 420 * k
            let big = CGRect(x: m.origin.x - r1, y: m.origin.y - r1, width: r1 * 2, height: r1 * 2)
            ctx.fill(Path(ellipseIn: big),
                     with: .radialGradient(Gradient(colors: [accent.opacity(0.25 * glow), accent.opacity(0)]),
                                           center: m.origin, startRadius: 0, endRadius: r1))
            let r2 = 130 * k
            let small = CGRect(x: m.origin.x - r2, y: m.origin.y - r2, width: r2 * 2, height: r2 * 2)
            ctx.fill(Path(ellipseIn: small),
                     with: .radialGradient(Gradient(colors: [accent.opacity(0.42 * glow), accent.opacity(0)]),
                                           center: m.origin, startRadius: 0, endRadius: r2))

            // the beam of light
            let len = 700 * k
            let cone = poly([m.w(0, -m.R),
                             m.w(len, -m.R - 0.27 * len),
                             m.w(len, m.R + 0.19 * len),
                             m.w(0, m.R)])
            ctx.fill(cone, with: .linearGradient(Gradient(colors: [accent.opacity(0.55 * glow), accent.opacity(0)]),
                                                 startPoint: m.origin, endPoint: m.w(len, 0)))
        }

        // foot
        let footRect = CGRect(x: m.base.x - 48 * k, y: m.base.y - 4 * k, width: 96 * k, height: 18 * k)
        ctx.fill(Path(ellipseIn: footRect), with: .color(Color(red: 22.0 / 255.0, green: 22.0 / 255.0, blue: 26.0 / 255.0)))

        // arms
        var arm = Path()
        arm.move(to: m.base)
        arm.addLine(to: m.knee)
        arm.addLine(to: m.tip)
        ctx.stroke(arm, with: .color(Color(red: 52.0 / 255.0, green: 52.0 / 255.0, blue: 60.0 / 255.0)),
                   style: StrokeStyle(lineWidth: 11 * k, lineCap: .round, lineJoin: .round))
        ctx.stroke(arm, with: .color(Color(red: 19.0 / 255.0, green: 19.0 / 255.0, blue: 23.0 / 255.0)),
                   style: StrokeStyle(lineWidth: 8 * k, lineCap: .round, lineJoin: .round))

        // shade
        let d = m.R * 0.86
        var dome: [CGPoint] = []
        for i in 0...36 {
            let deg = 90.0 + 180.0 * CGFloat(i) / 36.0
            let th = deg * CGFloat.pi / 180.0
            dome.append(m.w(d * cos(th), m.R * sin(th)))
        }
        let domePath = poly(dome)
        let domeLight = Color(red: 92.0 / 255.0, green: 94.0 / 255.0, blue: 102.0 / 255.0)
        let domeDark = Color(red: 26.0 / 255.0, green: 27.0 / 255.0, blue: 31.0 / 255.0)
        ctx.fill(domePath, with: .linearGradient(Gradient(colors: [domeLight, domeDark]),
                                                 startPoint: m.w(-d, -m.R), endPoint: m.w(0, m.R)))
        if glow > 0.02 {
            ctx.fill(domePath, with: .color(accent.opacity(0.19 * glow)))
        }
        var opening: [CGPoint] = []
        for i in 0..<36 {
            let th = 2.0 * CGFloat.pi * CGFloat(i) / 36.0
            opening.append(m.w(8 * k * cos(th), m.R * sin(th)))
        }
        let offColor = Color(red: 46.0 / 255.0, green: 47.0 / 255.0, blue: 52.0 / 255.0)
        let onColor = LampPalette.mix(accent, Color.white, 0.6)
        ctx.fill(poly(opening), with: .color(LampPalette.mix(offColor, onColor, glow)))

        // joints
        dot(&ctx, m.base, 7 * k)
        dot(&ctx, m.knee, 7 * k)
        dot(&ctx, m.w(-m.R * 0.86 * 0.96, m.R * 0.16), 6.5 * k)

        // the pull-string and its ring
        var string = Path()
        string.move(to: m.anchor)
        string.addLine(to: m.ring)
        ctx.stroke(string, with: .color(Color(white: 0.7)), lineWidth: 1.3)
        let rr: CGFloat = (m.dragging ? 9 : 8) * max(k, 0.8)
        let ringRect = CGRect(x: m.ring.x - rr, y: m.ring.y - rr, width: rr * 2, height: rr * 2)
        ctx.fill(Path(ellipseIn: ringRect), with: .color(accent))
        let hole = CGRect(x: m.ring.x - rr * 0.42, y: m.ring.y - rr * 0.42, width: rr * 0.84, height: rr * 0.84)
        ctx.fill(Path(ellipseIn: hole), with: .color(Color(red: 20.0 / 255.0, green: 20.0 / 255.0, blue: 24.0 / 255.0)))

        // hint next to the ring
        if m.dragging || m.clock < 8 {
            let text = m.lightOn ? "Pull to turn off" : "Pull to turn on"
            let label = ctx.resolve(Text(text).font(.system(size: 11)).foregroundColor(Color(white: 0.9)))
            let ts = label.measure(in: CGSize(width: 220, height: 40))
            let box = CGRect(x: m.ring.x + 16 * max(k, 0.8), y: m.ring.y - (ts.height + 8) / 2,
                             width: ts.width + 16, height: ts.height + 8)
            let boxPath = Path(roundedRect: box, cornerRadius: 4)
            ctx.fill(boxPath, with: .color(Color(red: 26.0 / 255.0, green: 28.0 / 255.0, blue: 32.0 / 255.0)))
            ctx.stroke(boxPath, with: .color(Color(white: 0.3)), lineWidth: 1)
            ctx.draw(label, at: CGPoint(x: box.minX + 8, y: box.midY), anchor: .leading)
        }
    }
}
