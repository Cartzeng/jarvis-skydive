import SwiftUI

private enum Palette {
    static let space = Color(red: 0.008, green: 0.018, blue: 0.047)
    static let cyan = Color(red: 0.37, green: 0.9, blue: 1)
    static let gold = Color(red: 1, green: 0.72, blue: 0.34)
}

/// 只绘制开场。动画时间与实际应用的启动状态相互独立。
struct OpeningSequence: View {
    let start: Date
    let reduced: Bool

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.height / 730, proxy.size.width / 638)
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduced)) { tick in
                let seconds = reduced ? 1.26 : min(2.3, max(0, tick.date.timeIntervalSince(start)))
                let reveal = ease((seconds - 0.41) / 0.8)
                let surge = ease((seconds - 1.40) / 0.57)
                let frame = OrbFrame(t: seconds, handoff: surge)
                ZStack {
                    Canvas(opaque: true, rendersAsynchronously: true) { context, size in
                        frame.draw(&context, size)
                    }
                    let spacing = (7 + 8 * reveal) * unit
                    Text("JARVIS")
                        .font(.system(size: 28 * unit, weight: .light, design: .rounded))
                        .tracking(spacing)
                        .padding(.leading, spacing)
                        .foregroundStyle(.white)
                        .shadow(color: Palette.cyan.opacity(0.65), radius: 12 * unit)
                        .opacity(reveal * (1 - 0.58 * surge))
                        .position(x: proxy.size.width / 2, y: proxy.size.height * 0.836)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .background(Palette.space)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Jarvis，正在打开 Skydive")
    }

    private func ease(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }
}

private struct OrbFrame: Sendable {
    let t: Double
    let handoff: Double
    private let tint = Palette.cyan
    private var pointer: CGPoint {
        CGPoint(x: -0.95 * exp(-2.1 * t) + 0.12 * sin(t * 2.3),
                y: 0.69 * cos(2.5 * t) * exp(-1.1 * t))
    }

    // 粒子先向球心汇聚，交接时沿各自半径向屏幕边缘散开。
    private func stream(_ g: inout GraphicsContext, reach: Double) {
        var trails = Path()
        var lights = Path()
        for i in 1...480 {
            let n = Double(i)
            let depth = 0.5 + 0.5 * sin(73.359 * n)
            let base = 116 + (reach - 116) * (n * 0.61803398875).truncatingRemainder(dividingBy: 1)
            let r = base * (1 + (1 - enter) * depth * 1.9 + handoff * depth * 0.78)
            let a = n * 3.883222 + 0.16 * depth * t
            let p = polar(r, a)
            let length = 0.44 + depth * (19 * (1 - enter) + 33 * handoff)
            trails.move(to: p)
            trails.addLine(to: polar(r + length, a))
            if i % 7 == 0 { lights.addPath(disk(p, 0.22 + 0.75 * depth)) }
        }
        g.stroke(trails, with: .color(tint.opacity(0.2)), lineWidth: 0.76)
        g.fill(lights, with: .color(tint.opacity(0.78)))
    }

    private let blue = Color(red: 0.08, green: 0.29, blue: 1)
    private let teal = Color(red: 0.06, green: 0.78, blue: 1)
    private let tau = Double.pi * 2
    private var power: Double { 0.35 * (1 - enter) + 0.94 * handoff }
    private var enter: Double { 1 - pow(1 - min(1, t / 1.15), 3) }

    func draw(_ g: inout GraphicsContext, _ size: CGSize) {
        g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.space))
        let scale = min(size.height / 730, size.width / 638)
        guard scale > 0 else { return }
        g.translateBy(x: size.width / 2, y: size.height * 0.445)
        g.scaleBy(x: scale, y: scale)
        g.blendMode = .plusLighter
        halo(&g, .zero, 460, blue, 0.20)
        halo(&g, CGPoint(x: 0, y: -60), 303, tint, 0.12)
        dust(&g)
        stream(&g, reach: hypot(size.width, size.height) / scale * 0.58)
        g.translateBy(x: pointer.x * 6, y: pointer.y * 6)
        casing(&g)
        let sizeCore = 0.08 + 0.92 * enter + 0.02 * sin(2.4*t) + power * 0.09
        g.scaleBy(x: sizeCore, y: sizeCore)
        halo(&g, .zero, 185, teal, 0.19 + 0.14 * power)
        orbit(&g, front: false)
        plasma(&g)
        orbit(&g, front: true)
        nucleus(&g)
    }

    private func polar(_ r: Double, _ a: Double) -> CGPoint {
        CGPoint(x: cos(a) * r, y: sin(a) * r)
    }

    private func disk(_ p: CGPoint, _ r: Double) -> Path {
        Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2*r, height: 2*r))
    }

    private func halo(_ g: inout GraphicsContext, _ p: CGPoint, _ r: Double, _ color: Color, _ alpha: Double) {
        let gradient = Gradient(stops: [
            .init(color: color.opacity(min(1, alpha)), location: 0),
            .init(color: color.opacity(min(1, alpha * 0.38)), location: 0.42),
            .init(color: .clear, location: 1)
        ])
        g.fill(disk(p, r), with: .radialGradient(gradient, center: p, startRadius: 0, endRadius: r))
    }

    // 固定种子分布，粒子连续运动而不逐帧随机闪烁。
    private func dust(_ g: inout GraphicsContext) {
        var small = Path(), large = Path()
        for i in 0..<340 {
            let n = Double(i)
            let depth = (sin(n * 13.726) + 1) * 0.5
            let r = 172 + (n * 73.3 + t * (1.4 + depth * 2)).truncatingRemainder(dividingBy: 300)
            let a = n * 2.399963 + t * 0.013 * (1.5 - depth)
            let x = cos(a) * r + pointer.x * 15 * depth
            let y = sin(a) * r * 0.73 + pointer.y * 15 * depth
            let dot = disk(CGPoint(x: x, y: y), 0.29 + 0.48 * depth)
            if i % 8 == 0 { large.addPath(dot) } else { small.addPath(dot) }
        }
        g.fill(small, with: .color(teal.opacity(0.34)))
        g.fill(large, with: .color(tint.opacity(0.65)))
    }

    private func casing(_ g: inout GraphicsContext) {
        let r = 190 + 78 * (1 - enter) + handoff * 16
        let spin = t * 0.24 + (1 - enter) * 2.2 + handoff * 0.58
        var marks = Path(), bright = Path()
        for i in 0..<240 {
            let a = Double(i) * tau / 240 + spin * 0.25
            if i % 20 == 0 {
                bright.move(to: polar(r + 10, a))
                bright.addLine(to: polar(r + 21, a))
            } else {
                marks.move(to: polar(r + 12, a))
                marks.addLine(to: polar(r + (i % 4 == 0 ? 19 : 15), a))
            }
        }
        g.stroke(marks, with: .color(tint.opacity(0.29)), lineWidth: 0.75)
        g.stroke(bright, with: .color(tint.opacity(0.87)), lineWidth: 1.4)
        for ring in [r - 14, r + 7, r + 24] {
            g.stroke(disk(.zero, ring), with: .color(teal.opacity(0.20)), lineWidth: 0.65)
        }
        for i in 0..<6 {
            let a = Double(i) * tau / 6
            var arc = Path()
            arc.addArc(center: .zero, radius: r, startAngle: .radians(a + spin),
                       endAngle: .radians(a + spin + 0.68), clockwise: false)
            g.stroke(arc, with: .color(tint.opacity(i % 3 == 0 ? 0.84 : 0.35)), lineWidth: 1.6)
            var inner = Path()
            inner.addArc(center: .zero, radius: r - 8, startAngle: .radians(a - spin * 1.8),
                         endAngle: .radians(a - spin * 1.8 + 0.18), clockwise: false)
            g.stroke(inner, with: .color(i % 3 == 0 ? Palette.gold : teal.opacity(0.8)), lineWidth: 2.8)
        }
        for i in 0..<2 {
            let p = polar(r, spin + Double(i) * .pi)
            halo(&g, p, 15, tint, 0.8)
            g.fill(disk(p, 1.65), with: .color(.white))
        }
        // 两侧的光栅与中心保持对齐。
        for sign in [-1.0, 1.0] {
            var rails = Path()
            for i in 0..<27 {
                let x = sign * (228 + Double(i) * 4.3)
                let h = 1.35 + 5 * pow(0.5 + 0.5 * cos(Double(i) * 0.48 - t * 1.4), 3)
                rails.move(to: CGPoint(x: x, y: -h))
                rails.addLine(to: CGPoint(x: x, y: h))
            }
            g.stroke(rails, with: .color(tint.opacity(0.35)), lineWidth: 1)
        }
    }

    // 倾斜圆轨道投影。背面线条比近处暗，光点按各自的角速度绕行。
    private func orbit(_ g: inout GraphicsContext, front: Bool) {
        for i in 0..<3 {
            let n = Double(i)
            let theta = n * .pi / 3 + t * 0.12 + pointer.x * 0.23 + handoff * 0.35
            let tilt = 1.15 + 0.22 * sin(n * 3 + t * 0.39) + pointer.y * 0.23
            let radius = 155 + 6 * n
            let c = cos(theta), s = sin(theta)
            func project(_ a: Double) -> CGPoint {
                let x = radius * cos(a), y = radius * sin(a) * cos(tilt)
                let depth = radius * sin(a) * sin(tilt)
                let f = 680 / (680 - depth)
                return CGPoint(x: (x * c - y * s) * f, y: (x * s + y * c) * f)
            }
            var path = Path()
            let offset = front ? 0.0 : Double.pi
            path.move(to: project(offset))
            for k in 1...90 { path.addLine(to: project(offset + .pi * Double(k) / 90)) }
            let color = i == 1 ? Palette.gold : tint
            g.stroke(path, with: .color(color.opacity(front ? 0.44 : 0.12)), lineWidth: front ? 0.85 : 0.55)
            let angle = t * (1.8 + n * 0.46) + 2.6 * n + handoff
            if (sin(angle) > 0) == front {
                let p = project(angle)
                for j in 1...22 {
                    let tail = project(angle - Double(j) * 0.014)
                    g.fill(disk(tail, 1.1 - Double(j) * 0.038),
                           with: .color(color.opacity(0.85 - Double(j) * 0.035)))
                }
                halo(&g, p, 14, color, front ? 0.9 : 0.42)
                g.fill(disk(p, front ? 1.9 : 1.25), with: .color(.white))
            }
        }
    }

    // 在球面经纬网格上叠加行波。每个顶点绕两轴旋转，再按深度投影到屏幕。
    private func plasma(_ g: inout GraphicsContext) {
        let yaw = t * 0.88 + pointer.x * 0.81
        let roll = 0.34 * sin(t * 0.57) + pointer.y * 0.8
        let ca = cos(yaw), sa = sin(yaw), cb = cos(roll), sb = sin(roll)
        let clock = t * 2.28 + handoff * 1.22
        var particles = [Path](repeating: Path(), count: 4)
        var strands = [Path](repeating: Path(), count: 4)
        for row in -22...22 {
            let lat = Double(row) * 0.067
            let v = sin(lat), h = cos(lat)
            let phase = lat * 5.0 - clock
            let drift = sin(lat * 7.5 + clock * 0.74)
            let count = 128
            var last = CGPoint.zero
            for i in 0...count {
                let angle = tau * Double(i) / Double(count)
                let crest = sin(3*angle + phase) * cos(2*lat + clock * 0.48)
                let wave = 0.51 * crest + 0.32 * sin(6*angle + drift * 2 + clock) + 0.17 * drift
                let r = 112 + (18 + 23 * power) * wave * h + 5 * drift
                let x = h * cos(angle) * r
                let y = (v + 0.058 * h * sin(4 * angle + phase)) * r
                let z = h * sin(angle) * r
                let u = x * ca - z * sa, w = x * sa + z * ca
                let depth = y * sb + w * cb
                let factor = 530 / (530 - depth)
                let point = CGPoint(x: u * factor, y: (y * cb - w * sb) * factor)
                let band = depth < -42 ? 0 : depth < 0 ? 1 : depth < 65 ? 2 : 3
                if i > 0 {
                    strands[band].move(to: last)
                    strands[band].addLine(to: point)
                }
                if i % 2 == 0 && i < count {
                    let size = (0.37 + Double(band) * 0.128 + 0.2 * crest) * factor
                    particles[band].addEllipse(in: CGRect(x: point.x - size, y: point.y - size,
                                                          width: size * 2, height: size * 2))
                }
                last = point
            }
        }
        let shades: [Color] = [blue, teal, tint, .white]
        for i in 0...3 {
            let shade = shades[i]
            g.stroke(strands[i], with: .color(shade.opacity([0.21, 0.34, 0.28, 0.14][i])), lineWidth: 0.7)
            g.fill(particles[i], with: .color(shade.opacity([0.43, 0.65, 0.87, 0.8][i])))
        }
    }

    private func nucleus(_ g: inout GraphicsContext) {
        let p = CGPoint(x: pointer.x * 11, y: pointer.y * 11)
        let breath = 0.5 + 0.5 * sin(2.18 * t)
        halo(&g, p, 85 + 28 * power, blue, 0.72)
        halo(&g, p, 47 + 12 * breath + 12 * power, tint, 0.85)
        halo(&g, p, 18 + 6 * breath + 9 * power, .white, 0.9)
        var lens = g
        lens.translateBy(x: p.x, y: p.y)
        lens.scaleBy(x: 1, y: 0.022 + 0.02 * handoff)
        halo(&lens, .zero, 195 + 420 * handoff, tint, 0.92)
        g.fill(disk(p, 3.5 + 1.4 * breath + 3 * power), with: .color(.white))
        if handoff > 0.01 {
            g.stroke(disk(.zero, 58 + handoff * 165), with: .color(tint.opacity(0.56 * handoff)), lineWidth: 1.5)
        }
    }
}
