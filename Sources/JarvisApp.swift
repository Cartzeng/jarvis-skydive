import AppKit
import SwiftUI

@main
@MainActor
struct JarvisApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = LaunchDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

/// 一次性的全屏开场。无需创建单独的桌面空间，也无需操作别的应用窗口。
@MainActor
private final class IntroWindow: NSWindow {
    var skip: (() -> Void)?

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            skip?()
            return
        }
        super.sendEvent(event)
    }
}

@MainActor
private final class LaunchDelegate: NSObject, NSApplicationDelegate {
    private var window: IntroWindow?
    private var opening: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var intro: Task<Void, Never>?
    private var follower: LauncherFollower?
    private var acceptReopenAt = ContinuousClock.now
    private var finished = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bar = NSMenu()
        let appMenu = NSMenu(title: "Jarvis")
        let item = bar.addItem(withTitle: "Jarvis", action: nil, keyEquivalent: "")
        item.submenu = appMenu
        appMenu.addItem(quitBothItem(key: "q"))
        let quitOnly = appMenu.addItem(withTitle: "仅退出 Jarvis",
                                       action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitOnly.keyEquivalentModifierMask = [.command, .option]
        quitOnly.target = NSApp
        NSApp.mainMenu = bar
        launch()
    }

    private func quitBothItem(key: String) -> NSMenuItem {
        let item = NSMenuItem(title: "退出 Skydive 和 Jarvis", action: #selector(quitBoth), keyEquivalent: key)
        item.target = self
        return item
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard !finished, window == nil, follower != nil else { return nil }
        let menu = NSMenu()
        menu.addItem(quitBothItem(key: ""))
        return menu
    }

    @objc private func quitBoth() {
        guard !finished, window == nil else { return }
        follower?.requestJointQuit()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 只响应明确的再次打开。切换焦点、拖动光球或点击原生输入框都不会触发退出。
        guard !finished, window == nil, follower != nil, ContinuousClock.now >= acceptReopenAt else {
            return false
        }
        if NSEvent.modifierFlags.contains(.option) {
            sender.terminate(nil)
        } else {
            quitBoth()
        }
        return false
    }

    private func launch() {
        acceptReopenAt = .now.advanced(by: .seconds(NSEvent.doubleClickInterval))
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            present(on: screen, reduced: reduce)
        }
        // 先让开场提交第一帧，再激活 Skydive。
        opening = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(34))
                let app = try await Skydive.open()
                guard let self, !self.finished else { return }
                self.timeout?.cancel()
                let tracker = LauncherFollower(app: app)
                self.follower = tracker
                tracker.start(behind: self.window)
            } catch is CancellationError {
                return
            } catch {
                self?.fail(error.localizedDescription)
            }
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) } catch { return }
            guard let self, self.follower == nil else { return }
            self.fail("系统未及时确认打开请求，请检查 Skydive 是否已经运行。")
        }
    }

    private func present(on screen: NSScreen, reduced: Bool) {
        let panel = IntroWindow(contentRect: screen.frame, styleMask: .borderless,
                                backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.hasShadow = false
        panel.isMovable = false
        panel.isOpaque = true
        panel.backgroundColor = .black
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        // Skydive Launcher 在本机的窗口层级为 104，高于普通菜单栏。
        panel.level = NSWindow.Level(rawValue: 112)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        let canvas = NSHostingView(rootView: OpeningSequence(start: .now, reduced: reduced))
        canvas.sizingOptions = []
        canvas.frame = NSRect(origin: .zero, size: screen.frame.size)
        canvas.autoresizingMask = [.width, .height]
        panel.contentView = canvas
        panel.setFrame(screen.frame, display: false)
        panel.skip = { [weak self] in
            self?.acceptReopenAt = .now.advanced(by: .seconds(NSEvent.doubleClickInterval))
            self?.dismiss()
        }
        window = panel
        panel.orderFrontRegardless()
        panel.displayIfNeeded()

        // 固定上限。即使 Skydive 冷启动较慢，也不让全屏画面持续遮挡桌面。
        intro = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(reduced ? 450 : 1880))
                guard let panel = self?.window else { return }
                // 冷启动时给跟随面板一个有上限的准备窗口。正常情况下无需额外等待。
                for _ in 0..<(reduced ? 5 : 16) {
                    if self?.follower?.readyForReveal == true { break }
                    try await Task.sleep(for: .milliseconds(24))
                }
                await NSAnimationContext.runAnimationGroup { context in
                    context.duration = reduced ? 0.12 : 0.34
                    context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    panel.animator().alphaValue = 0
                }
                self?.dismiss()
            } catch { return }
        }
    }

    private func dismiss() {
        intro?.cancel()
        window?.orderOut(nil)
        window = nil
        follower?.reveal()
    }

    private func fail(_ message: String) {
        guard !finished else { return }
        finished = true
        opening?.cancel()
        timeout?.cancel()
        dismiss()
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "未能打开 Skydive"
        alert.informativeText = message
        alert.runModal()
        NSApp.terminate(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        finished = true
        follower?.stop()
        opening?.cancel()
        timeout?.cancel()
        intro?.cancel()
        window?.orderOut(nil)
    }
}
