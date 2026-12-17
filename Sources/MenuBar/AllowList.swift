import Foundation

/// One app in the system's "Allow in the Menu Bar" list.
struct TrackedApp: Equatable {
    /// The bundle identifier the system files the app under, or the executable's URL for an unbundled binary.
    let id: String
    /// The processes whose icons the app's switch governs. Often a helper, not the app itself.
    let owners: [String]
    let isAllowed: Bool
}

/// The two ways the system may file a running process: under its bundle identifier or under its executable.
struct ProcessIdentity: Equatable {
    let bundleID: String?
    /// A file URL with symbolic links resolved, the form the system records.
    let executable: String?

    var names: [String] { [bundleID, executable].compactMap { $0 } }
}

/// The value of `trackedApplications`: a binary property list holding a dictionary encoded as an array of
/// alternating keys and values.
///
///     key:   { bundle: { _0: "com.example.App" } }  or  { adhocBinary: { _0: { relative: "file:///…" } } }
///     value: { location: <key>, menuItemLocations: [<key>…], isAllowed: Bool }
struct TrackedApps {
    enum FormatError: Error { case unexpectedLayout }

    private var pairs: [Any]
    private(set) var isModified = false

    init(data: Data) throws {
        guard let pairs = try PropertyListSerialization.propertyList(from: data, format: nil) as? [Any],
              pairs.count.isMultiple(of: 2) else { throw FormatError.unexpectedLayout }
        self.pairs = pairs
    }

    func data() throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: pairs, format: .binary, options: 0)
    }

    var apps: [TrackedApp] {
        stride(from: 0, to: pairs.count, by: 2).compactMap { index in
            guard let id = Self.identifier(pairs[index]), let value = pairs[index + 1] as? [String: Any],
                  let isAllowed = value["isAllowed"] as? Bool else { return nil }
            let owners = (value["menuItemLocations"] as? [Any] ?? []).compactMap(Self.identifier)
            return TrackedApp(id: id, owners: owners, isAllowed: isAllowed)
        }
    }

    mutating func setAllowed(_ allowed: Bool, for id: String) {
        edit(id) { value in
            guard value["isAllowed"] as? Bool == !allowed else { return false }
            value["isAllowed"] = allowed
            return true
        }
    }

    /// Puts `processes` among the icon owners of an app.
    ///
    /// The agent applies a switch only to the icons of the owners listed for the app, and it replaces that
    /// list whenever another copy of the app shows up, a development build for instance. The icon of the
    /// copy that was running before then ignores the switch until the agent restarts. Which of its two
    /// names the agent files a process under cannot be told from outside, so both are listed. With
    /// `onlyUnknown`, a process already listed under either name is left alone.
    mutating func addOwners(_ processes: [ProcessIdentity], for id: String, onlyUnknown: Bool) {
        edit(id) { value in
            var locations = value["menuItemLocations"] as? [Any] ?? []
            let listed = Set(locations.compactMap(Self.identifier))
            let missing = processes
                .filter { !onlyUnknown || listed.isDisjoint(with: $0.names) }
                .flatMap(\.names)
                .filter { !listed.contains($0) }
            guard !missing.isEmpty else { return false }
            locations += Set(missing).sorted().map(Self.location)
            value["menuItemLocations"] = locations
            return true
        }
    }

    private mutating func edit(_ id: String, _ change: (inout [String: Any]) -> Bool) {
        for index in stride(from: 0, to: pairs.count, by: 2) where Self.identifier(pairs[index]) == id {
            guard var value = pairs[index + 1] as? [String: Any], change(&value) else { continue }
            pairs[index + 1] = value
            isModified = true
        }
    }

    private static func identifier(_ location: Any) -> String? {
        guard let location = location as? [String: Any] else { return nil }
        if let bundle = location["bundle"] as? [String: Any] { return bundle["_0"] as? String }
        if let binary = location["adhocBinary"] as? [String: Any] { return (binary["_0"] as? [String: Any])?["relative"] as? String }
        return nil
    }

    private static func location(_ identifier: String) -> [String: Any] {
        identifier.hasPrefix("file:") ? ["adhocBinary": ["_0": ["relative": identifier]]] : ["bundle": ["_0": identifier]]
    }
}

/// Reads and writes the "Allow in the Menu Bar" switches of System Settings › Menu Bar, which live in
/// Control Center's group container.
enum AllowList {
    struct Snapshot {
        fileprivate var settings: [String: Any]
        var list: TrackedApps
    }

    private static let key = "trackedApplications"
    static let domain = PreferenceDomain(path: FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter").path)

    static var isAccessible: Bool { domain.isReadable }

    static func read() throws -> Snapshot {
        let settings = try domain.export()
        guard let data = settings[key] as? Data else { throw PreferenceDomain.Failure.noAccess }
        return Snapshot(settings: settings, list: try TrackedApps(data: data))
    }

    /// Hands the list back to the system if it was modified. The whole domain is replaced, so a snapshot
    /// should not be held for long. Returns whether anything was written.
    @discardableResult
    static func write(_ snapshot: Snapshot) throws -> Bool {
        guard snapshot.list.isModified else { return false }
        var settings = snapshot.settings
        settings[key] = try snapshot.list.data()
        try domain.replace(with: settings)
        return true
    }
}
