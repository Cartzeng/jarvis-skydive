import AppKit
import Security

/// 在已知的两个安装位置中优先复用运行中的 Skydive。
enum Skydive {
    static let identifier = "com.openai.sky.dive"

    struct LaunchError: LocalizedError, Sendable {
        let reason: String
        var errorDescription: String? { reason }
    }

    private static func signedApplication(at url: URL) -> Bool {
        let path = url.standardizedFileURL
        guard path.resolvingSymlinksInPath().path == path.path,
              let bundle = Bundle(url: path), bundle.bundleIdentifier == identifier,
              bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String == "APPL",
              let exe = bundle.executableURL, FileManager.default.isExecutableFile(atPath: exe.path)
        else { return false }

        let policy = "anchor apple generic and identifier \"com.openai.sky.dive\" and certificate leaf[subject.OU] = \"2DC432GLL2\""
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(path as CFURL, [], &code) == errSecSuccess,
              let code,
              SecRequirementCreateWithString(policy as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return false }
        let flags = SecCSFlags(rawValue: kSecCSDoNotValidateResources).union(.noNetworkAccess)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    private static func resolve(running: [String]) throws -> URL {
        let local = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/skydive/Skydive.app", isDirectory: true)
        let embedded = URL(fileURLWithPath: "/Applications/ChatGPT.app/Contents/Resources/Skydive.app",
                           isDirectory: true)
        let known = [local, embedded]
        let live = running.compactMap { path in known.first { $0.path == path } }
        let order = live + known.filter { !live.contains($0) }
        guard let url = order.first(where: { signedApplication(at: $0) }) else {
            throw LaunchError(reason: "没有找到签名匹配的 Skydive。请确认本机的 Skydive 仍可使用。")
        }
        return url
    }

    @MainActor static func open() async throws -> NSRunningApplication {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .filter { !$0.isTerminated }
            .sorted { $0.isActive && !$1.isActive }
            .compactMap { $0.bundleURL?.resolvingSymlinksInPath().path }

        let destination = try await Task.detached(priority: .userInitiated) {
            try resolve(running: running)
        }.value
        try Task.checkCancellation()
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        config.allowsRunningApplicationSubstitution = false
        config.promptsUserIfNeeded = false
        config.addsToRecentItems = false
        let app = try await NSWorkspace.shared.openApplication(at: destination, configuration: config)
        try Task.checkCancellation()
        guard app.bundleIdentifier == identifier, !app.isTerminated,
              app.bundleURL?.resolvingSymlinksInPath().path == destination.path else {
            throw LaunchError(reason: "Skydive 没有保持运行。")
        }
        if app.isHidden { app.unhide() }
        if !app.isActive {
            if NSApp.isActive {
                NSApp.yieldActivation(to: app)
                _ = app.activate(from: .current, options: [.activateAllWindows])
            } else {
                _ = app.activate(options: [.activateAllWindows])
            }
        }
        return app
    }
}
