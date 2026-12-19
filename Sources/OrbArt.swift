import AppKit
import QuartzCore

/// 小尺寸的 Jarvis 轨道图标，动画只表示装饰效果，不代表语音或录音状态。
@MainActor
final class OrbArt: NSView {
    private let sphere = CAGradientLayer()
    private let cross = CAShapeLayer()
    private let crossPlate = CALayer()
    private let field = CAShapeLayer()
    private let tracer = CAShapeLayer()
    private let dial = CALayer()
    private var lastMode: LauncherLayout.Mode?
    private var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func reset() {
        lastMode = nil
    }

    func align(at point: CGPoint, layout: LauncherLayout, top: CGFloat) {
        let changed = lastMode != layout.mode
        let diameter = layout.diameter
        let typing = layout.isTyping
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sphere.position = point
        sphere.setAffineTransform(CGAffineTransform(scaleX: diameter / 56, y: diameter / 56))
        sphere.isHidden = layout.mode == .transition
        field.isHidden = !typing
        tracer.isHidden = !typing || reduced
        if changed {
            crossPlate.isHidden = true
            dial.opacity = 1
        }
        if typing {
            // 装饰轮廓在原生输入框外侧。中间完全透明，既不绘制也不读取输入内容。
            let extra = max(0, layout.height - 150)
            let rect = CGRect(x: point.x - 124, y: top - 79.5 - extra, width: 248, height: 43 + extra)
            let outline = CGPath(roundedRect: rect, cornerWidth: 21.5, cornerHeight: 21.5, transform: nil)
            field.path = outline
            tracer.path = outline
        }
        if changed {
            field.removeAllAnimations()
            tracer.removeAllAnimations()
            crossPlate.removeAllAnimations()
            dial.removeAnimation(forKey: "pulse")
        }
        CATransaction.commit()
        defer { lastMode = layout.mode }
        guard changed, !reduced else { return }
        if typing && lastMode != .transition {
            let draw = CABasicAnimation(keyPath: "strokeEnd")
            draw.fromValue = 0.12
            draw.toValue = 1.0
            draw.timingFunction = CAMediaTimingFunction(name: .easeOut)
            draw.duration = 0.26
            field.add(draw, forKey: "draw")
        }
        if typing {
            let sweep = CABasicAnimation(keyPath: "lineDashPhase")
            sweep.fromValue = 0
            sweep.toValue = -562
            sweep.duration = 2.8
            sweep.repeatCount = .infinity
            tracer.add(sweep, forKey: "trace")
        }
        if !typing {
            hint()
        }
    }

    func setQuitReady(_ ready: Bool) {
        let visible = ready && lastMode == .typing
        guard !crossPlate.isHidden != visible else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        crossPlate.isHidden = !visible
        dial.opacity = visible ? 0.58 : 1
        CATransaction.commit()
        if visible && !reduced {
            let appear = CABasicAnimation(keyPath: "transform.scale")
            appear.fromValue = 0.35
            appear.toValue = 1.0
            appear.duration = 0.17
            appear.timingFunction = CAMediaTimingFunction(name: .easeOut)
            crossPlate.add(appear, forKey: "appear")
        }
    }

    func hint() {
        guard !reduced else { return }
        let pulse = CAKeyframeAnimation(keyPath: "transform.scale")
        pulse.values = [1.0, 1.058, 1.0]
        pulse.duration = 0.30
        dial.add(pulse, forKey: "pulse")
    }

    func highlightClose(_ active: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(reduced ? 0 : 0.10)
        crossPlate.backgroundColor = active ? NSColor(srgbRed: 0.75, green: 0.13, blue: 0.14, alpha: 1).cgColor
                                             : NSColor(srgbRed: 0.015, green: 0.10, blue: 0.18, alpha: 1).cgColor
        crossPlate.borderColor = active ? NSColor.white.cgColor : NSColor.cyan.cgColor
        CATransaction.commit()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let base = CALayer()
        base.frame = bounds
        layer = base
        wantsLayer = true
        setAccessibilityElement(false)
        let sky = NSColor(srgbRed: 0.02, green: 0.08, blue: 0.17, alpha: 1).cgColor
        let ice = NSColor(srgbRed: 0.45, green: 0.95, blue: 1, alpha: 1).cgColor
        let cyan = NSColor(srgbRed: 0.0, green: 0.65, blue: 1, alpha: 1).cgColor
        let white = NSColor.white.cgColor
        let gold = NSColor(srgbRed: 1, green: 0.74, blue: 0.37, alpha: 1).cgColor

        sphere.type = .radial
        sphere.bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        sphere.position = CGPoint(x: 30, y: 30)
        sphere.startPoint = CGPoint(x: 0.5, y: 0.5)
        sphere.endPoint = CGPoint(x: 1, y: 1)
        sphere.colors = [white, ice, cyan, sky, sky, cyan]
        sphere.locations = [0, 0.11, 0.18, 0.58, 0.93, 1]
        sphere.cornerRadius = 28
        sphere.masksToBounds = true
        sphere.borderWidth = 0.7
        sphere.borderColor = ice
        base.addSublayer(sphere)

        dial.frame = sphere.bounds
        sphere.addSublayer(dial)
        let arc = CAShapeLayer()
        arc.path = CGPath(ellipseIn: sphere.bounds.insetBy(dx: 5.7, dy: 5.7), transform: nil)
        arc.strokeColor = ice
        arc.fillColor = nil
        arc.lineDashPattern = [28, 3, 2, 2]
        arc.lineWidth = 1.2
        dial.addSublayer(arc)

        for index in 0..<3 {
            let orbit = CALayer()
            orbit.frame = sphere.bounds
            orbit.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(index) * .pi / 3 - .pi / 6))
            let path = CAShapeLayer()
            path.path = CGPath(ellipseIn: CGRect(x: 9.5, y: 19.8, width: 37, height: 16.4), transform: nil)
            path.fillColor = nil
            path.strokeColor = index == 1 ? cyan : ice
            path.lineWidth = 0.96
            orbit.addSublayer(path)
            let star = CALayer()
            star.frame = CGRect(x: 44.9, y: 26.4, width: 3.2, height: 3.2)
            star.cornerRadius = 1.6
            star.backgroundColor = index == 1 ? gold : white
            star.shadowColor = star.backgroundColor
            star.shadowRadius = 2.2
            star.shadowOpacity = 1
            star.shadowOffset = .zero
            orbit.addSublayer(star)
            dial.addSublayer(orbit)
        }

        let core = CALayer()
        core.frame = CGRect(x: 24.2, y: 24.2, width: 7.6, height: 7.6)
        core.cornerRadius = 3.8
        core.backgroundColor = white
        core.shadowColor = ice
        core.shadowOpacity = 1
        core.shadowOffset = .zero
        core.shadowRadius = 4
        sphere.addSublayer(core)
        crossPlate.frame = CGRect(x: 9.5, y: 9.5, width: 37, height: 37)
        crossPlate.cornerRadius = 18.5
        crossPlate.borderWidth = 1.2
        crossPlate.isHidden = true
        crossPlate.backgroundColor = sky
        crossPlate.borderColor = ice
        let glyph = CGMutablePath()
        glyph.move(to: CGPoint(x: 11, y: 11))
        glyph.addLine(to: CGPoint(x: 26, y: 26))
        glyph.move(to: CGPoint(x: 26, y: 11))
        glyph.addLine(to: CGPoint(x: 11, y: 26))
        cross.frame = crossPlate.bounds
        cross.path = glyph
        cross.lineCap = .round
        cross.strokeColor = white
        cross.lineWidth = 3.2
        crossPlate.addSublayer(cross)
        sphere.addSublayer(crossPlate)
        for path in [field, tracer] {
            path.frame = bounds
            path.fillColor = nil
            path.lineCap = .round
            path.isHidden = true
            base.addSublayer(path)
        }
        field.lineWidth = 1.25
        field.strokeColor = cyan.copy(alpha: 0.72)
        field.shadowColor = cyan
        field.shadowOpacity = 0.6
        field.shadowRadius = 4
        field.shadowOffset = .zero
        tracer.lineWidth = 1.8
        tracer.lineDashPattern = [48, 233]
        tracer.strokeColor = ice
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }

        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -Double.pi * 2
        spin.duration = 16
        spin.repeatCount = .infinity
        dial.add(spin, forKey: "orbit")
        let glow = CABasicAnimation(keyPath: "transform.scale")
        glow.fromValue = 0.78
        glow.toValue = 1.08
        glow.duration = 1.35
        glow.autoreverses = true
        glow.repeatCount = .infinity
        glow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        core.add(glow, forKey: "pulse")
    }

    required init?(coder: NSCoder) { nil }
}
