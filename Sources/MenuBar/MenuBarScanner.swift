import AppKit
import ApplicationServices

/// On macOS 27 every status item is drawn by MenuBarAgent, which exposes one AXGroup per item in each
/// display's menu bar window. The group's first child belongs to the process that owns the item.
enum MenuBarScanner {
    static let agentBundleID = "com.apple.MenuBarAgent"

    static var agent: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: agentBundleID).first
    }

    /// The processes that have an icon on the bar, including icons behind the system overflow button.
    /// `nil` when the bar cannot be read: no Accessibility permission, locked screen, agent restarting.
    static func iconOwners() -> Set<pid_t>? {
        guard let agent else { return nil }
        let app = AXUIElementCreateApplication(agent.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.6)
        let windows = children(of: app, attribute: kAXWindowsAttribute)
        guard !windows.isEmpty else { return nil }
        var owners: Set<pid_t> = []
        var sawItem = false
        for item in windows.flatMap({ children(of: $0, attribute: kAXChildrenAttribute) }) {
            guard let content = children(of: item, attribute: kAXChildrenAttribute).first else { continue }
            sawItem = true
            var pid: pid_t = 0
            AXUIElementGetPid(content, &pid)
            if pid != agent.processIdentifier { owners.insert(pid) }
        }
        // The clock and Control Center are always there; a bar without any item is not laid out yet.
        return sawItem ? owners : nil
    }

    private static func children(of element: AXUIElement, attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }
}
