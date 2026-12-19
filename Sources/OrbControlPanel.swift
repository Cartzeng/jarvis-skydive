import AppKit

/// 光球面板本身始终穿透。此小面板仅覆盖关闭图形，避免输入框、拖动区或发送键被拦截。
@MainActor
final class OrbControlPanel: NSPanel {
    enum Purpose { case guardCorner, quit }
    var onClose: (() -> Void)?
    var onHighlight: ((Bool) -> Void)?
    var onGuardClick: (() -> Void)?
    private var purpose: Purpose?
    private var down: CGPoint?
    private var hovering = false
    var isArmed: Bool { down != nil }
    private let hitArea = NSView(frame: .zero)
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 24, height: 24),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Jarvis · 退出"
        isOpaque = false
        // 极淡的背景供窗口服务器识别命中区域。视觉效果由下方的光球面板绘制。
        backgroundColor = NSColor.black.withAlphaComponent(0.02)
        isFloatingPanel = true
        isReleasedWhenClosed = false
        isRestorable = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        contentView = hitArea
    }

    func show(_ mode: Purpose, center: CGPoint, level: Int) {
        let side: CGFloat = mode == .guardCorner ? 21 : 26
        let frame = CGRect(x: floor(center.x - side / 2), y: floor(center.y - side / 2),
                           width: side, height: side)
        if purpose != mode || self.frame != frame || self.level.rawValue != level {
            dismiss()
            purpose = mode
            self.level = NSWindow.Level(rawValue: level)
            setFrame(frame, display: true)
            hitArea.toolTip = mode == .quit ? "退出 Skydive 和 Jarvis" : "点光球中心展开输入框"
            setAccessibilityElement(mode == .quit)
            setAccessibilityRole(.button)
            setAccessibilityLabel("退出 Skydive 和 Jarvis")
        }
        if !isVisible { orderFrontRegardless() }
        let active = mode == .quit && contains(NSEvent.mouseLocation)
        if active != hovering {
            hovering = active
            onHighlight?(active)
        }
    }

    private func contains(_ p: CGPoint) -> Bool {
        hypot(p.x - frame.midX, p.y - frame.midY) <= frame.width / 2
    }

    func dismiss() {
        if isVisible { orderOut(nil) }
        if hovering { onHighlight?(false) }
        hovering = false
        purpose = nil
        down = nil
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let p = convertPoint(toScreen: event.locationInWindow)
            down = event.clickCount == 1 && contains(p) ? p : nil
        case .leftMouseDragged:
            let p = convertPoint(toScreen: event.locationInWindow)
            if let down, hypot(p.x - down.x, p.y - down.y) > 4 { self.down = nil }
        case .leftMouseUp:
            let p = convertPoint(toScreen: event.locationInWindow)
            let start = down
            down = nil
            guard let start, contains(p), hypot(p.x - start.x, p.y - start.y) <= 4,
                  isVisible, let purpose else { return }
            if purpose == .quit { onClose?() } else { onGuardClick?() }
        default:
            super.sendEvent(event)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard isVisible, purpose == .quit else { return false }
        onClose?()
        return true
    }
}
