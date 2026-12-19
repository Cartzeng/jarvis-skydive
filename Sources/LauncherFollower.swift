import AppKit
import CoreGraphics

/// 坐标均以原生 Launcher 的上边缘为基准，单位为点。
struct LauncherLayout: Equatable {
    enum Mode { case floating, typing, transition }
    let mode: Mode
    let height: CGFloat

    init?(frame: CGRect, wasTyping: Bool) {
        guard abs(frame.width - 509) < 1 else { return nil }
        height = frame.height.rounded()
        switch height {
        case 157:
            mode = .floating
        case 116, 150:
            // 纯输入框、输入框下带小图标。两者的输入栏中心均为 y=58。
            mode = .typing
        case 117...156:
            mode = .transition
        case 158...276 where wasTyping:
            mode = .transition
        default:
            return nil
        }
    }

    var isTyping: Bool { mode != .floating }
    var centerFromTop: CGFloat { isTyping ? 96 + max(0, height - 150) : 53 }
    var diameter: CGFloat { isTyping ? 33 : 73 }
    var hitFromTop: CGFloat { isTyping ? 58 : 60 }
    var allowsQuit: Bool { mode == .typing }
}

/// 只跟随签名已核对的进程，不读窗口标题、语音、输入文字或屏幕像素。
@MainActor
final class LauncherFollower {
    private let app: NSRunningApplication
    private let panel = OrbPanel()
    private let control = OrbControlPanel()
    private weak var intro: NSWindow?
    private var followTask: Task<Void, Never>?
    private var trackedID: CGWindowID?
    private var lastFrame: CGRect?
    private var lastLayout: LauncherLayout?
    private var fastUntil = ContinuousClock.now
    private var actionAfter = ContinuousClock.now
    private var quitPendingUntil: ContinuousClock.Instant?
    private var lastLayer: Int = 0
    private(set) var readyForReveal = false

    init(app: NSRunningApplication) { self.app = app }

    func start(behind window: NSWindow?) {
        intro = window
        guard followTask == nil else { return }
        control.onClose = { [weak self] in self?.quitFromOrb() }
        control.onHighlight = { [weak self] active in self?.panel.art.highlightClose(active) }
        control.onGuardClick = { [weak self] in self?.panel.art.hint() }
        followTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if self.app.isTerminated {
                    self.stop()
                    NSApp.terminate(nil)
                    return
                }
                let delay = self.update()
                do { try await Task.sleep(for: delay) } catch { return }
            }
        }
    }

    func reveal() {
        intro = nil
        actionAfter = .now.advanced(by: .milliseconds(240))
        fastUntil = .now.advanced(by: .milliseconds(400))
        _ = update()
    }

    func stop() {
        followTask?.cancel()
        followTask = nil
        hide()
    }

    private func hide() {
        control.dismiss()
        if panel.isVisible { panel.orderOut(nil) }
        lastFrame = nil
        lastLayout = nil
        readyForReveal = false
        panel.art.reset()
    }

    private struct Candidate {
        let id: CGWindowID
        let rect: CGRect
        let layer: Int
        let alpha: Double
        let layout: LauncherLayout
    }

    private func candidate() -> Candidate? {
        let list: CFArray?
        if let trackedID {
            list = CGWindowListCopyWindowInfo(.optionIncludingWindow, trackedID)
        } else {
            list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        }
        guard let rows = list as? [[String: Any]] else { return nil }
        var match: Candidate?
        for row in rows {
            guard (row[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == app.processIdentifier,
                  (row[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue == true,
                  let id = (row[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let level = (row[kCGWindowLayer as String] as? NSNumber)?.intValue, level >= 0,
                  let info = row[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: info as CFDictionary),
                  let layout = LauncherLayout(frame: rect, wasTyping: lastLayout?.isTyping == true)
            else { continue }
            let alpha = (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            guard alpha > 0.05 else { continue }
            guard match == nil else { return nil }
            match = Candidate(id: id, rect: rect, layer: level, alpha: alpha, layout: layout)
        }
        return match
    }

    private func isExposed(_ item: Candidate, primary: NSScreen) -> Bool {
        // 在输入框的中央检测遮挡，避开输入框下方透明区域及自绘的 ×。
        let point = CGPoint(x: item.rect.midX,
                            y: primary.frame.maxY - item.rect.minY - item.layout.hitFromTop)
        guard NSScreen.screens.contains(where: { $0.frame.contains(point) }) else { return false }
        let below = intro?.windowNumber ?? 0
        let hit = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: below)
        return hit == Int(item.id) || hit == panel.windowNumber
    }

    /// 释放小球上的 × 时再次核对原生窗口，防止拖动或动画换位误关。
    private func quitFromOrb() {
        guard !app.isHidden, ContinuousClock.now >= actionAfter,
              let current = candidate(), current.id == trackedID, current.rect == lastFrame,
              current.layout.allowsQuit, let primary = NSScreen.screens.first,
              isExposed(current, primary: primary) else { return }
        requestJointQuit()
    }

    /// 应用图标和光球共用退出流程。浮窗隐藏时，仍能通过应用图标退出。
    func requestJointQuit() {
        guard intro == nil, quitPendingUntil == nil, !app.isTerminated,
              app.bundleIdentifier == Skydive.identifier else { return }
        control.dismiss()
        quitPendingUntil = .now.advanced(by: .seconds(4))
        // 仅请求正常退出。由 isTerminated 确认完成后再退出 Jarvis。
        if !app.terminate() { quitPendingUntil = nil }
    }

    private func update() -> Duration {
        let now = ContinuousClock.now
        if let end = quitPendingUntil, now >= end { quitPendingUntil = nil }
        guard !app.isHidden, let primary = NSScreen.screens.first else {
            hide()
            return .milliseconds(240)
        }
        guard let item = candidate() else {
            let wasKnown = trackedID != nil
            trackedID = nil
            hide()
            if wasKnown { fastUntil = now.advanced(by: .milliseconds(260)) }
            return intro != nil || now < fastUntil ? .milliseconds(20) : .milliseconds(210)
        }
        trackedID = item.id
        if let intro, intro.level.rawValue <= item.layer + 2 {
            intro.level = NSWindow.Level(rawValue: min(NSWindow.Level.screenSaver.rawValue, item.layer + 4))
        }
        guard isExposed(item, primary: primary) else {
            hide()
            return intro == nil ? .milliseconds(65) : .milliseconds(15)
        }

        let layout = item.layout
        let top = primary.frame.maxY - item.rect.minY
        let x = item.rect.midX
        let center = CGPoint(x: x, y: top - layout.centerFromTop)
        // 面板原点对齐到整数点，余下的半点在图层坐标内补齐。
        let origin = CGPoint(x: floor(x) - OrbPanel.size.width / 2, y: floor(top) - OrbPanel.size.height)
        let local = CGPoint(x: center.x - origin.x, y: center.y - origin.y)
        let layer = min(NSWindow.Level.screenSaver.rawValue - 1, item.layer + 1)
        if panel.level.rawValue != layer { panel.level = .init(rawValue: layer) }

        let changed = item.rect != lastFrame || lastLayout != layout || lastLayer != item.layer
        if changed {
            control.dismiss()
            fastUntil = now.advanced(by: .milliseconds(340))
            actionAfter = now.advanced(by: .milliseconds(240))
        }
        if lastLayout != layout || !panel.isVisible || lastFrame?.midX != x || lastFrame?.minY != item.rect.minY {
            panel.art.align(at: local, layout: layout, top: top - origin.y)
        }
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if panel.alphaValue != item.alpha { panel.alphaValue = item.alpha }
        if !panel.isVisible {
            panel.orderFrontRegardless()
            panel.displayIfNeeded()
        }
        lastFrame = item.rect
        lastLayout = layout
        lastLayer = item.layer
        readyForReveal = layout.mode != .transition

        let cursor = NSEvent.mouseLocation
        let near = abs(cursor.x - x) < 165 && abs(cursor.y - center.y) < 110
        let pressing = NSEvent.pressedMouseButtons & 1 != 0
        if near && pressing { fastUntil = now.advanced(by: .milliseconds(260)) }

        if intro != nil || quitPendingUntil != nil || item.alpha < 0.95 {
            control.dismiss()
        } else if layout.allowsQuit {
            // 光球出现后短暂锁定，第一次点击只展开原生输入，不触发退出。
            if now >= actionAfter && (!pressing || control.isArmed) {
                control.show(.quit, center: center, level: layer + 1)
            }
        } else if layout.mode == .floating {
            // 原生悬停叉号位于左上角。只拦截被圆面挡住的这一小块，中心保持可拖动。
            if !pressing || control.isArmed {
                control.show(.guardCorner, center: CGPoint(x: x - 21, y: top - 39), level: layer + 1)
            }
        } else {
            control.dismiss()
        }
        panel.art.setQuitReady(control.isVisible && layout.allowsQuit)
        if now < fastUntil || intro != nil { return .milliseconds(12) }
        return near ? .milliseconds(18) : .milliseconds(92)
    }
}

@MainActor
private final class OrbPanel: NSPanel {
    static let size = CGSize(width: 284, height: 268)
    let art = OrbArt(frame: NSRect(origin: .zero, size: OrbPanel.size))
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init() {
        let box = art.frame
        super.init(contentRect: box, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Jarvis Orb"
        isReleasedWhenClosed = false
        isRestorable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isMovable = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        contentView = art
        setAccessibilityElement(false)
    }
}
