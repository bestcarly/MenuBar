import Foundation

/// Where each icon sits on the bar, as `MenuBarAgent` remembers it.
///
/// The dictionary maps `status:<owner>::<autosave name>` to a number that only matters as a sort key: a
/// larger one is further left. The owner is a bundle identifier or, for a binary the agent files under its
/// executable, the executable's name. The agent ignores a new position for an icon that is on the bar and
/// uses it the next time the icon joins the bar, which is what happens when its app is switched back on.
///
/// An app that sets `NSStatusItem Preferred Position <name>` in its own preferences has no entry here; the
/// agent takes the app's number until an entry appears, and goes back to it when the entry is removed.
enum ItemPositions {
    private static let key = "TrailingItemPreferredPositions"
    private static let legacyPrefix = "NSStatusItem Preferred Position "
    static let step = 0.001

    static let domain = PreferenceDomain(path: FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Group Containers/com.apple.MenuBar/Library/Preferences/com.apple.MenuBar").path)

    static func key(owner: String, name: String) -> String { "status:\(owner)::\(name)" }

    /// The keys of the icons that belong to `owners`, given as the system files them: bundle identifiers
    /// and executable URLs.
    static func keys(ownedBy owners: [String], in positions: [String: Double]) -> Set<String> {
        let prefixes = owners.map { key(owner: URL(string: $0).flatMap { $0.isFileURL ? $0.lastPathComponent : nil } ?? $0, name: "") }
        return Set(positions.keys.filter { key in prefixes.contains(where: key.hasPrefix) })
    }

    /// The positions an app asks for in its own preferences, by key.
    static func legacyPositions(of bundleID: String) -> [String: Double] {
        let appID = bundleID as CFString
        let names = CFPreferencesCopyKeyList(appID, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
        var positions: [String: Double] = [:]
        for name in names where name.hasPrefix(legacyPrefix) {
            let value = CFPreferencesCopyValue(name as CFString, appID, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? NSNumber
            positions[key(owner: bundleID, name: String(name.dropFirst(legacyPrefix.count)))] = value?.doubleValue
        }
        return positions
    }

    /// Lines `keys` up directly to the left of `anchor`, in the order they are in now. `fallback` gives the
    /// current position of a key that has no entry yet.
    static func grouped(_ positions: [String: Double], keys: Set<String>, fallback: [String: Double], leftOf anchor: Double) -> [String: Double] {
        let current = { (key: String) in positions[key] ?? fallback[key] ?? .infinity }
        var result = positions
        let ordered = keys.sorted { current($0) == current($1) ? $0 < $1 : current($0) < current($1) }
        for (index, key) in ordered.enumerated() { result[key] = anchor + step * Double(index + 1) }
        return result
    }

    /// Lets `edit` change the positions and hands them back to the system if they differ.
    static func update(_ edit: (inout [String: Double]) -> Void) throws {
        var settings = try domain.export()
        let before = settings[key] as? [String: Double] ?? [:]
        var positions = before
        edit(&positions)
        guard positions != before else { return }
        settings[key] = positions
        try domain.replace(with: settings)
    }
}
