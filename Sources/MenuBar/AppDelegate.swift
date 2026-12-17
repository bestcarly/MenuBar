import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum Key {
        static let didShowHelp = "didShowAllowListHelp"
    }

    private var controller: MenuBarController!
    private var permissionTimer: Timer?
    private var terminationSignal: DispatchSourceSignal?
    private var watchdog: Process?
    private var watchdogStarts = 0
    private var didShowSystemPrompt = false
    private var isReady = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let bundleID = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains(where: { $0 != .current && !$0.isTerminated }) {
            NSApp.terminate(nil)
            return
        }
        // `kill` would otherwise end the app with its tucked icons still switched off.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        // Not called directly: terminating may wait in a nested run loop, which would block the main queue
        // this handler runs on, and with it the very work the app is waiting for.
        source.setEventHandler { NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0) }
        source.resume()
        terminationSignal = source

        controller = MenuBarController()
        controller.onPermissionNeeded = { [weak self] in self?.requestPermissions() }
        controller.onShowHelp = { [weak self] in self?.showHelp() }
        if hasPermissions { ready() } else { requestPermissions() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard isReady, controller.hasTuckedApps else { return .terminateNow }
        controller.restoreAll { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    private var hasPermissions: Bool { AXIsProcessTrusted() && AllowList.isAccessible }

    private func ready() {
        guard !isReady else { return }
        isReady = true
        startWatchdog()
        controller.start()
        guard !UserDefaults.standard.bool(forKey: Key.didShowHelp) else { return }
        UserDefaults.standard.set(true, forKey: Key.didShowHelp)
        showHelp()
        if !controller.hasTuckedApps { controller.chooseApps() }
    }

    private func startWatchdog() {
        guard let executable = Bundle.main.executableURL, watchdogStarts < 5 else { return }
        watchdogStarts += 1
        let process = Process()
        process.executableURL = executable
        process.arguments = [Watchdog.flag, String(getpid())]
        process.terminationHandler = { [weak self] _ in
            // It only exits once this app is gone, so it was killed.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.startWatchdog() }
        }
        try? process.run()
        watchdog = process
    }

    private func requestPermissions() {
        if !AXIsProcessTrusted(), !didShowSystemPrompt {
            // The system prompt appears once and adds the app to the Accessibility list.
            didShowSystemPrompt = true
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        } else if !AXIsProcessTrusted() {
            askToOpenSettings(
                title: "MenuBar 需要“辅助功能”权限",
                text: "用于查看哪些 App 在菜单栏里有图标。请在“系统设置 › 隐私与安全性 › 辅助功能”中打开 MenuBar。",
                pane: "Privacy_Accessibility")
        } else {
            askToOpenSettings(
                title: "MenuBar 需要“完全磁盘访问权限”",
                text: "MenuBar 通过系统的“允许在菜单栏中显示”开关来收起图标，这个开关保存在受保护的系统偏好里。请在“系统设置 › 隐私与安全性 › 完全磁盘访问权限”中打开 MenuBar。",
                pane: "Privacy_AllFiles")
        }
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self, self.hasPermissions else { return }
            timer.invalidate()
            self.permissionTimer = nil
            self.ready()
        }
    }

    private func askToOpenSettings(title: String, text: String, pane: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "稍后")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "MenuBar 使用说明"
        alert.informativeText = """
        1. 右键菜单栏里的 MenuBar 图标（带箭头的圆圈），选“选择要收起的图标…”，勾选不想常驻菜单栏的 App。
        2. 勾选的 App 图标会从菜单栏消失。点击 MenuBar 图标，它们出现在 MenuBar 图标左侧，可以照常使用；鼠标离开菜单栏约 10 秒后自动收起，再点一次则立即收起。
        3. 展开时如果放不下，系统会先把其他图标收进刘海旁的 «。按住 ⌘ 把 MenuBar 图标往右拖，展开时能容纳的图标更多。
        4. 退出 MenuBar 时，所有图标恢复显示，并回到原来的位置。

        MenuBar 用的是“系统设置 › 菜单栏”里“允许在菜单栏中显示”的开关。
        """
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
