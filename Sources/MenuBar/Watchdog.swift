import Foundation

/// A second process of this executable that outlives the app. An app that crashes or is killed cannot
/// switch its tucked icons back on, and nothing else would: the switches are persistent system settings.
enum Watchdog {
    static let flag = "--watchdog"

    private static var parentExit: DispatchSourceProcess?
    private static var isRestoring = false

    static func run(parent: pid_t) -> Never {
        // Whatever ends the app tends to be aimed at this process too; it has to survive long enough to act.
        [SIGTERM, SIGINT, SIGHUP].forEach { signal($0, SIG_IGN) }
        let source = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
        source.setEventHandler(handler: restore)
        source.resume()
        parentExit = source
        if kill(parent, 0) != 0, errno == ESRCH { DispatchQueue.main.async(execute: restore) }
        dispatchMain()
    }

    /// After a normal quit the app has done all of this already and nothing is left to write.
    private static func restore() {
        guard !isRestoring else { return }
        isRestoring = true
        let tucked = Set(UserDefaults.standard.stringArray(forKey: MenuBarController.tuckedAppsKey) ?? [])
        guard !tucked.isEmpty else { exit(0) }
        debugLog("watchdog: the app is gone, releasing \(tucked.count) apps")
        AllowListSync().sync(tucked: [], revealed: false, released: tucked) { _ in exit(0) }
        // Nothing may keep this process around for good.
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { exit(1) }
    }
}
