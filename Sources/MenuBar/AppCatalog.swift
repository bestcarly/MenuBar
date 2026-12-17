import AppKit

extension ProcessIdentity {
    init(_ app: NSRunningApplication) {
        bundleID = app.bundleIdentifier
        executable = app.executableURL.map { url in
            guard let resolved = realpath(url.path, nil) else { return url.absoluteString }
            defer { free(resolved) }
            return URL(fileURLWithPath: String(cString: resolved)).absoluteString
        }
    }
}

/// Maps running processes to the entries of the system's allow list, and entries to something presentable.
struct AppCatalog {
    let tracked: [TrackedApp]

    /// The list entry that governs the icons of a process. An app's own entry wins over an entry that
    /// merely lists it as an icon owner, which happens when one app launched another.
    func entryID(for process: ProcessIdentity) -> String? {
        if let own = tracked.first(where: { process.names.contains($0.id) }) { return own.id }
        return tracked.first { $0.owners.contains(where: process.names.contains) }?.id
    }

    func entryID(for app: NSRunningApplication) -> String? {
        entryID(for: ProcessIdentity(app))
    }

    func entryIDs(for pids: Set<pid_t>) -> Set<String> {
        Set(pids.compactMap { NSRunningApplication(processIdentifier: $0) }.compactMap(entryID))
    }

    func entryIDs(for apps: [NSRunningApplication]) -> Set<String> {
        Set(apps.compactMap(entryID))
    }

    /// The processes among `pids` that an entry governs.
    func processes(of id: String, among pids: Set<pid_t>) -> [ProcessIdentity] {
        pids.compactMap { NSRunningApplication(processIdentifier: $0) }.map(ProcessIdentity.init).filter { entryID(for: $0) == id }
    }

    /// Every name the system may file an entry's icons under.
    func ownerNames(of id: String) -> [String] {
        [id] + (tracked.first { $0.id == id }?.owners ?? [])
    }

    /// Where the app behind an entry lives, preferring a running process: its icon often belongs to a
    /// helper nested inside the app the user knows.
    func bundlePath(for id: String) -> String? {
        let running = NSWorkspace.shared.runningApplications.first { entryID(for: $0) == id }
        let url = running?.bundleURL ?? running?.executableURL
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            ?? URL(string: id).flatMap { $0.isFileURL ? $0 : nil }
        guard let components = url?.pathComponents else { return nil }
        guard let outermost = components.firstIndex(where: { $0.hasSuffix(".app") }) else { return url?.path }
        return NSString.path(withComponents: Array(components[...outermost]))
    }
}
