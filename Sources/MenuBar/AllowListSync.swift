import AppKit

/// Puts the switches of the managed apps into the wanted state and sees to it that the bar follows.
///
/// Requests run one after the other on a private queue. Each one writes its switches; only the latest one
/// goes on to watch the bar, so a quick series of clicks does not queue up waits.
final class AllowListSync {
    struct Outcome {
        /// The running processes of the apps kept off the bar: icon owners and the apps they belong to.
        let tuckedProcesses: Set<pid_t>
    }

    private enum Key {
        static let savedPositions = "savedPositions"
        static let unresponsiveApps = "unresponsiveApps"
        static let togglePosition = "NSStatusItem Preferred Position toggle"
    }

    private enum Timing {
        static let poll: TimeInterval = 0.25
        static let settle: TimeInterval = 2.5
        static let repairSettle: TimeInterval = 1.5
        static let restartSettle: TimeInterval = 6
        static let minimumRestartInterval: TimeInterval = 15
        /// An app that has just started may not have put up its icon yet.
        static let launchGrace: TimeInterval = 8
    }

    /// Marks a saved position that did not exist before this app created it.
    private static let noPosition = -1.0

    private let queue = DispatchQueue(label: "com.bestcarly.MenuBar.sync", qos: .userInitiated)
    private let defaults = UserDefaults.standard
    private let lock = NSLock()
    private var latestRequest = 0
    private var lastAgentRestart = Date.distantPast
    /// Apps an agent restart was already spent on. One that needs another is not suffering from a deaf agent.
    private var restartedFor: Set<String> = []

    /// - Parameters:
    ///   - tucked: the apps the user keeps off the bar; they are switched on while `revealed`.
    ///   - released: apps to switch on for good, back where their icons were before they were tucked.
    func sync(tucked: Set<String>, revealed: Bool, released: Set<String> = [], completion: ((Result<Outcome, Error>) -> Void)? = nil) {
        lock.lock()
        latestRequest += 1
        let request = latestRequest
        lock.unlock()
        queue.async {
            let result = Result { try self.perform(tucked: tucked, revealed: revealed, released: released, request: request) }
            if case .failure(let error) = result { debugLog("sync failed: \(error)") }
            DispatchQueue.main.async { completion?(result) }
        }
    }

    private func isLatest(_ request: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return request == latestRequest
    }

    private func perform(tucked: Set<String>, revealed: Bool, released: Set<String>, request: Int) throws -> Outcome {
        var wanted = Dictionary(uniqueKeysWithValues: tucked.map { ($0, revealed) })
        released.forEach { wanted[$0] = true }

        var snapshot = try AllowList.read()
        let catalog = AppCatalog(tracked: snapshot.list.apps)
        let changing = Set(snapshot.list.apps.filter { wanted[$0.id] == !$0.isAllowed }.map(\.id))
        let ownersBefore = MenuBarScanner.iconOwners()
        let onBarBefore = ownersBefore.map(catalog.entryIDs) ?? []
        let outcome = Outcome(tuckedProcesses: Set(NSWorkspace.shared.runningApplications
            .filter { app in catalog.entryID(for: app).map(tucked.contains) ?? false }.map(\.processIdentifier)))

        // Positions only take effect for icons that are off the bar, so they go in before the switches.
        arrangePositions(catalog: catalog, grouping: revealed ? changing.intersection(tucked) : [],
                         restoring: changing.intersection(released), forgetting: released)

        for (id, allowed) in wanted {
            snapshot.list.setAllowed(allowed, for: id)
            if !allowed, let ownersBefore {
                snapshot.list.addOwners(catalog.processes(of: id, among: ownersBefore), for: id, onlyUnknown: true)
            }
        }
        let wrote = try AllowList.write(snapshot)
        debugLog("sync \(request): revealed=\(revealed) changing=\(changing.sorted()) released=\(released.sorted()) wrote=\(wrote)")
        guard isLatest(request) else { return outcome }

        var strays = settle(wanted, catalog: catalog, within: Timing.settle, request: request)
        if !strays.isEmpty {
            strays = try repair(strays, wanted: wanted, catalog: catalog, onlyUnknown: true, request: request)
        }
        guard isLatest(request) else { return outcome }

        // An app that followed its switch on its own proves that the agent is listening.
        let onBarAfter = MenuBarScanner.iconOwners().map(catalog.entryIDs)
        let followed = changing.filter { id in
            guard let onBarAfter, !strays.contains(id) else { return false }
            return wanted[id] == true ? !onBarBefore.contains(id) && onBarAfter.contains(id) : onBarBefore.contains(id) && !onBarAfter.contains(id)
        }
        var unresponsive = unresponsiveApps.subtracting(followed)
        restartedFor.subtract(followed)

        if !strays.isEmpty {
            // Only a switch flipped just now that nothing reacted to speaks for a deaf agent.
            let mayRestart = followed.isEmpty && !strays.isDisjoint(with: changing) && !strays.isSubset(of: restartedFor)
                && Date().timeIntervalSince(lastAgentRestart) > Timing.minimumRestartInterval
            debugLog("sync \(request): strays=\(strays.sorted()) followed=\(followed.sorted()) restart=\(mayRestart)")
            if mayRestart, restartAgent() {
                restartedFor.formUnion(strays)
                strays = settle(wanted, catalog: catalog, within: Timing.restartSettle, request: request)
            }
            if !strays.isEmpty {
                strays = try repair(strays, wanted: wanted, catalog: catalog, onlyUnknown: false, request: request)
            }
            debugLog("sync \(request): unresponsive=\(strays.sorted())")
            // Whatever is left does not react to its switch. Waiting for it again would only cost time.
            if isLatest(request) { unresponsive.formUnion(strays) }
        }
        defaults.set(unresponsive.sorted(), forKey: Key.unresponsiveApps)
        return outcome
    }

    // MARK: - Watching the bar

    private var unresponsiveApps: Set<String> {
        Set(defaults.stringArray(forKey: Key.unresponsiveApps) ?? [])
    }

    /// The apps whose icons contradict their switch. Pure, so that it can be tested.
    ///
    /// - Parameters:
    ///   - onBar: the apps that have an icon on the bar.
    ///   - expected: the apps that would have one if they were allowed to.
    static func strays(wanted: [String: Bool], onBar: Set<String>, expected: Set<String>, ignoring: Set<String>) -> Set<String> {
        Set(wanted.filter { id, allowed in
            !ignoring.contains(id) && (allowed ? expected.contains(id) && !onBar.contains(id) : onBar.contains(id))
        }.keys)
    }

    /// `nil` while the bar cannot be read.
    private func strays(_ wanted: [String: Bool], catalog: AppCatalog) -> Set<String>? {
        guard let owners = MenuBarScanner.iconOwners() else { return nil }
        let threshold = Date().addingTimeInterval(-Timing.launchGrace)
        let settled = NSWorkspace.shared.runningApplications.filter { ($0.launchDate ?? .distantPast) < threshold }
        return Self.strays(wanted: wanted, onBar: catalog.entryIDs(for: owners), expected: catalog.entryIDs(for: settled),
                           ignoring: unresponsiveApps)
    }

    /// Waits for the bar to match the switches and returns the apps that still do not.
    private func settle(_ wanted: [String: Bool], catalog: AppCatalog, within limit: TimeInterval, request: Int) -> Set<String> {
        let deadline = Date().addingTimeInterval(limit)
        while true {
            let strays = strays(wanted, catalog: catalog)
            if strays?.isEmpty == true { return [] }
            guard Date() < deadline, isLatest(request) else { return strays ?? [] }
            Thread.sleep(forTimeInterval: Timing.poll)
        }
    }

    /// Lists the processes behind the stray icons as owners of their apps, see `TrackedApps.addOwners`, and
    /// returns the apps that are still stray. Nothing is written or waited for if the list has them already.
    private func repair(_ strays: Set<String>, wanted: [String: Bool], catalog: AppCatalog, onlyUnknown: Bool, request: Int) throws -> Set<String> {
        guard isLatest(request) else { return strays }
        var snapshot = try AllowList.read()
        let onBar = MenuBarScanner.iconOwners() ?? []
        let running = Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
        for id in strays {
            // An icon that should be gone names its owner itself; for a missing one every process of the app is a candidate.
            let candidates = wanted[id] == true ? running : onBar
            snapshot.list.addOwners(catalog.processes(of: id, among: candidates), for: id, onlyUnknown: onlyUnknown)
        }
        guard try AllowList.write(snapshot) else { return strays }
        debugLog("sync \(request): listed the owners of \(strays.sorted()), onlyUnknown=\(onlyUnknown)")
        return settle(wanted, catalog: catalog, within: Timing.repairSettle, request: request)
    }

    /// `MenuBarAgent` sometimes stops hearing about changes to its preferences. A new agent reads them
    /// afresh; launchd starts one within a second and every icon redraws once.
    private func restartAgent() -> Bool {
        guard let old = MenuBarScanner.agent?.processIdentifier else { return false }
        lastAgentRestart = Date()
        kill(old, SIGTERM)
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            Thread.sleep(forTimeInterval: Timing.poll)
            if let agent = MenuBarScanner.agent, agent.processIdentifier != old { return true }
        }
        return false
    }

    // MARK: - Positions

    /// - Parameters:
    ///   - grouping: hidden apps about to be shown; their icons are to come back right next to the toggle.
    ///   - restoring: hidden apps whose icons are to come back where they were before this app moved them.
    ///   - forgetting: apps whose saved positions are no longer needed.
    private func arrangePositions(catalog: AppCatalog, grouping: Set<String>, restoring: Set<String>, forgetting: Set<String>) {
        var saved = defaults.dictionary(forKey: Key.savedPositions) as? [String: Double] ?? [:]
        guard !grouping.isEmpty || (!saved.isEmpty && !forgetting.isEmpty) else { return }
        let owners = { (apps: Set<String>) in apps.flatMap(catalog.ownerNames) }
        do {
            try ItemPositions.update { positions in
                for key in ItemPositions.keys(ownedBy: owners(restoring), in: positions) {
                    guard let original = saved[key] else { continue }
                    positions[key] = original == Self.noPosition ? nil : original
                }
                for key in ItemPositions.keys(ownedBy: owners(forgetting), in: saved) { saved[key] = nil }

                guard !grouping.isEmpty, let anchor = togglePosition(in: positions) else { return }
                let names = owners(grouping)
                let legacy = names.filter { !$0.hasPrefix("file:") }.map(ItemPositions.legacyPositions)
                    .reduce(into: [:]) { $0.merge($1) { first, _ in first } }
                let keys = ItemPositions.keys(ownedBy: names, in: positions).union(legacy.keys)
                for key in keys where saved[key] == nil { saved[key] = positions[key] ?? Self.noPosition }
                positions = ItemPositions.grouped(positions, keys: keys, fallback: legacy, leftOf: anchor)
            }
        } catch {
            debugLog("positions: \(error)")
        }
        defaults.set(saved, forKey: Key.savedPositions)
    }

    /// The toggle's own sort key. It asks for a position in this app's preferences, see `ItemPositions`;
    /// the agent records one of its own once the user has dragged the icon.
    private func togglePosition(in positions: [String: Double]) -> Double? {
        let owners = [Bundle.main.bundleIdentifier, ProcessInfo.processInfo.processName].compactMap { $0 }
        return owners.compactMap { positions[ItemPositions.key(owner: $0, name: "toggle")] }.first
            ?? (defaults.object(forKey: Key.togglePosition) as? NSNumber)?.doubleValue
    }
}
