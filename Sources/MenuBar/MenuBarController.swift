import AppKit
import ApplicationServices
import ServiceManagement

final class MenuBarController: NSObject {
    static let tuckedAppsKey = "tuckedApps"

    private enum Key {
        static let togglePosition = "NSStatusItem Preferred Position toggle"
    }

    private enum Timing {
        static let autoTuckSeconds = 10
    }

    var onPermissionNeeded: (() -> Void)?
    var onShowHelp: (() -> Void)?

    private let toggle: NSStatusItem
    private let selection = SelectionWindowController()
    private let allowList = AllowListSync()
    private let workQueue = DispatchQueue(label: "com.bestcarly.MenuBar.work", qos: .userInitiated)

    /// Allow-list entries of the apps the user chose to keep off the bar.
    private var tuckedApps: Set<String> {
        didSet { UserDefaults.standard.set(tuckedApps.sorted(), forKey: Self.tuckedAppsKey) }
    }
    private var isRevealed = false
    private var revealTimer: Timer?
    private var idleSeconds = 0
    private var tuckedProcesses: Set<pid_t> = []
    /// The windows above normal level that were already there when the icons were revealed.
    private var windowsAtReveal: Set<CGWindowID> = []

    var hasTuckedApps: Bool { !tuckedApps.isEmpty }

    override init() {
        let defaults = UserDefaults.standard
        tuckedApps = Set(defaults.stringArray(forKey: Self.tuckedAppsKey) ?? [])
        // A new item goes to the far left, where a full bar would collapse it out of sight at once.
        if defaults.object(forKey: Key.togglePosition) == nil { defaults.set(250, forKey: Key.togglePosition) }
        toggle = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        toggle.autosaveName = "toggle"
        super.init()

        toggle.button?.target = self
        toggle.button?.action = #selector(toggleClicked)
        toggle.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        selection.model.onToggle = { [weak self] id, isTucked in self?.setTucked(isTucked, app: id) }
        updateAppearance()
    }

    func start() {
        sync()
    }

    /// Puts every tucked icon back before the app goes away: nobody could reveal them afterwards.
    func restoreAll(completion: @escaping () -> Void) {
        revealTimer?.invalidate()
        let tucked = tuckedApps
        // Icons return to their old places only if they are off the bar when they are released.
        allowList.sync(tucked: tucked, revealed: false) { [allowList] _ in
            allowList.sync(tucked: [], revealed: false, released: tucked) { _ in completion() }
        }
    }

    // MARK: - Reveal / tuck

    private func sync(releasing released: Set<String> = []) {
        allowList.sync(tucked: tuckedApps, revealed: isRevealed, released: released) { [weak self] result in
            switch result {
            case .success(let outcome): self?.tuckedProcesses = outcome.tuckedProcesses
            case .failure(PreferenceDomain.Failure.noAccess): self?.onPermissionNeeded?()
            case .failure: break
            }
        }
    }

    private func setRevealed(_ revealed: Bool) {
        isRevealed = revealed
        updateAppearance()
        revealTimer?.invalidate()
        revealTimer = nil
        if revealed {
            idleSeconds = 0
            windowsAtReveal = Set(Self.overlayWindows().keys)
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.countIdleSecond() }
            RunLoop.main.add(timer, forMode: .common)
            revealTimer = timer
        }
        sync()
    }

    /// Tucks the icons away again once the pointer has left the menu bar and none of them has a menu open.
    private func countIdleSecond() {
        if pointerIsInMenuBar || tuckedAppHasMenuOpen {
            idleSeconds = 0
            return
        }
        idleSeconds += 1
        if idleSeconds >= Timing.autoTuckSeconds { setRevealed(false) }
    }

    private var pointerIsInMenuBar: Bool {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.contains { screen in
            // A menu bar that hides itself takes no room from the visible frame.
            let height = max(screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top, NSStatusBar.system.thickness)
            return screen.frame.contains(pointer) && pointer.y >= screen.frame.maxY - height
        }
    }

    /// The on-screen windows above normal level, where menus and popovers live, with their owners.
    private static func overlayWindows() -> [CGWindowID: pid_t] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.reduce(into: [:]) { result, window in
            guard let id = window[kCGWindowNumber as String] as? CGWindowID, let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = window[kCGWindowLayer as String] as? Int, layer > 0 else { return }
            result[id] = pid
        }
    }

    /// A menu or popover stays open when its icon is tucked away, but it should not lose its icon mid-use.
    /// Windows that were up before the reveal do not count: some apps keep an overlay on screen all the time.
    private var tuckedAppHasMenuOpen: Bool {
        Self.overlayWindows().contains { id, pid in tuckedProcesses.contains(pid) && !windowsAtReveal.contains(id) }
    }

    private func setTucked(_ isTucked: Bool, app id: String) {
        if isTucked { tuckedApps.insert(id) } else { tuckedApps.remove(id) }
        updateAppearance()
        sync(releasing: isTucked ? [] : [id])
    }

    // MARK: - Clicks

    private func updateAppearance() {
        let image = NSImage(systemSymbolName: isRevealed ? "chevron.right.circle" : "chevron.left.circle",
                            accessibilityDescription: "MenuBar")
        image?.isTemplate = true
        toggle.button?.image = image
        toggle.button?.toolTip = isRevealed ? "点击收起图标" : hasTuckedApps ? "点击显示收起的图标，右键更多选项" : "点击选择要收起的图标"
    }

    private var hasPermissions: Bool {
        if AXIsProcessTrusted(), AllowList.isAccessible { return true }
        onPermissionNeeded?()
        return false
    }

    @objc private func toggleClicked() {
        // Clicks arrive through MenuBarAgent without modifier flags, so the keyboard state is read as well.
        let event = NSApp.currentEvent
        let modifiers = (event?.modifierFlags ?? []).union(NSEvent.modifierFlags)
        if event?.type == .rightMouseUp || modifiers.contains(.control) {
            showMenu()
        } else if !hasTuckedApps {
            chooseApps()
        } else if hasPermissions {
            setRevealed(!isRevealed)
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "选择要收起的图标…", action: #selector(chooseApps), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: "开机自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "使用说明…", action: #selector(showHelp), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 MenuBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        guard let button = toggle.button else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 6), in: button)
    }

    /// Lists the apps that have an icon on the bar now, plus the ones already tucked away.
    @objc func chooseApps() {
        guard hasPermissions else { return }
        // An app taken off the list gets its icon's old place back, which takes the icon being off the bar.
        if isRevealed { setRevealed(false) }
        let tucked = tuckedApps
        workQueue.async {
            guard let tracked = try? AllowList.read().list.apps else { return }
            let catalog = AppCatalog(tracked: tracked)
            let onBar = MenuBarScanner.iconOwners().map(catalog.entryIDs) ?? []
            let own = catalog.entryID(for: .current)
            let paths = onBar.union(tucked).filter { $0 != own }.map { ($0, catalog.bundlePath(for: $0)) }
            DispatchQueue.main.async {
                let apps = paths.map { id, path in
                    SelectableApp(id: id,
                                  name: path.map { (FileManager.default.displayName(atPath: $0) as NSString).deletingPathExtension } ?? id,
                                  icon: path.map(NSWorkspace.shared.icon(forFile:)) ?? NSImage(named: NSImage.applicationIconName) ?? NSImage(),
                                  isTucked: tucked.contains(id))
                }
                self.selection.show(apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
            }
        }
    }

    @objc private func showHelp() {
        onShowHelp?()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法更改开机自动启动"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
