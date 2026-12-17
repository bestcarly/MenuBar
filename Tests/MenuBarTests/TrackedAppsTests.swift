import XCTest
@testable import MenuBar

final class TrackedAppsTests: XCTestCase {
    private func bundle(_ id: String) -> [String: Any] { ["bundle": ["_0": id]] }
    private func binary(_ url: String) -> [String: Any] { ["adhocBinary": ["_0": ["relative": url]]] }

    private func entry(_ key: [String: Any], owners: [[String: Any]], allowed: Bool) -> [Any] {
        [key, ["location": key, "menuItemLocations": owners, "isAllowed": allowed] as [String: Any]]
    }

    /// The layout `MenuBarAgent` writes: a dictionary flattened into alternating keys and values.
    private func fixture() throws -> TrackedApps {
        let pairs = entry(bundle("com.electron.lark"), owners: [bundle("com.electron.lark.helper")], allowed: true)
            + entry(bundle("com.example.hidden"), owners: [bundle("com.example.hidden")], allowed: false)
            + entry(binary("file:///tmp/Tool"), owners: [binary("file:///tmp/Tool")], allowed: true)
        return try TrackedApps(data: PropertyListSerialization.data(fromPropertyList: pairs, format: .binary, options: 0))
    }

    private func reread(_ tracked: TrackedApps) throws -> [TrackedApp] {
        try TrackedApps(data: tracked.data()).apps
    }

    func testReadsAppsWithTheirIconOwners() throws {
        XCTAssertEqual(try fixture().apps, [
            TrackedApp(id: "com.electron.lark", owners: ["com.electron.lark.helper"], isAllowed: true),
            TrackedApp(id: "com.example.hidden", owners: ["com.example.hidden"], isAllowed: false),
            TrackedApp(id: "file:///tmp/Tool", owners: ["file:///tmp/Tool"], isAllowed: true),
        ])
    }

    func testSwitchingAnAppOffSurvivesARoundTripAndLeavesTheOthersAlone() throws {
        var tracked = try fixture()
        tracked.setAllowed(false, for: "com.electron.lark")
        XCTAssertTrue(tracked.isModified)
        XCTAssertEqual(try reread(tracked).map(\.isAllowed), [false, false, true])
        XCTAssertEqual(try reread(tracked).map(\.owners), [["com.electron.lark.helper"], ["com.example.hidden"], ["file:///tmp/Tool"]])
    }

    func testAnAppAlreadyInThatStateOrNotListedLeavesTheListUnmodified() throws {
        var tracked = try fixture()
        tracked.setAllowed(false, for: "com.example.hidden")
        tracked.setAllowed(false, for: "com.example.unknown")
        XCTAssertFalse(tracked.isModified)
        tracked.setAllowed(false, for: "file:///tmp/Tool")
        XCTAssertTrue(tracked.isModified)
    }

    func testRejectsDataThatIsNotAnArrayOfPairs() throws {
        let odd = try PropertyListSerialization.data(fromPropertyList: [bundle("a")], format: .binary, options: 0)
        XCTAssertThrowsError(try TrackedApps(data: odd))
        let dictionary = try PropertyListSerialization.data(fromPropertyList: ["a": 1], format: .binary, options: 0)
        XCTAssertThrowsError(try TrackedApps(data: dictionary))
    }

    // MARK: - Owners

    /// A copy of the app in another place, which the agent files under its bundle identifier or its executable.
    private let copy = ProcessIdentity(bundleID: "com.example.hidden", executable: "file:///Applications/Hidden.app/Contents/MacOS/Hidden")

    func testAnUnlistedProcessIsAddedUnderBothOfItsNames() throws {
        var tracked = try fixture()
        let helper = ProcessIdentity(bundleID: "com.example.hidden.helper", executable: "file:///Applications/Hidden.app/Contents/MacOS/Helper")
        tracked.addOwners([helper], for: "com.example.hidden", onlyUnknown: true)
        XCTAssertEqual(try reread(tracked)[1].owners,
                       ["com.example.hidden", "com.example.hidden.helper", "file:///Applications/Hidden.app/Contents/MacOS/Helper"])
        XCTAssertEqual(try reread(tracked)[1].isAllowed, false)
    }

    func testAProcessListedUnderOneNameIsLeftAloneUnlessAsked() throws {
        var tracked = try fixture()
        tracked.addOwners([copy], for: "com.example.hidden", onlyUnknown: true)
        XCTAssertFalse(tracked.isModified)
        tracked.addOwners([copy], for: "com.example.hidden", onlyUnknown: false)
        XCTAssertEqual(try reread(tracked)[1].owners, ["com.example.hidden", "file:///Applications/Hidden.app/Contents/MacOS/Hidden"])
    }

    func testAddingOwnersTwiceChangesNothingTheSecondTime() throws {
        var tracked = try fixture()
        tracked.addOwners([copy], for: "com.example.hidden", onlyUnknown: false)
        var again = try TrackedApps(data: tracked.data())
        again.addOwners([copy], for: "com.example.hidden", onlyUnknown: false)
        XCTAssertFalse(again.isModified)
    }

    // MARK: - Catalog

    func testAnAppsOwnEntryWinsOverAnEntryThatOnlyListsItAsOwner() {
        let catalog = AppCatalog(tracked: [
            TrackedApp(id: "com.launcher", owners: ["com.launcher", "com.tool"], isAllowed: true),
            TrackedApp(id: "com.tool", owners: ["com.tool"], isAllowed: true),
            TrackedApp(id: "com.parent", owners: ["com.parent.helper"], isAllowed: true),
            TrackedApp(id: "com.host", owners: ["file:///tmp/build/Tool"], isAllowed: true),
        ])
        XCTAssertEqual(catalog.entryID(for: ProcessIdentity(bundleID: "com.tool", executable: nil)), "com.tool")
        XCTAssertEqual(catalog.entryID(for: ProcessIdentity(bundleID: "com.parent.helper", executable: nil)), "com.parent")
        XCTAssertEqual(catalog.entryID(for: ProcessIdentity(bundleID: nil, executable: "file:///tmp/build/Tool")), "com.host")
        XCTAssertNil(catalog.entryID(for: ProcessIdentity(bundleID: "com.unknown", executable: "file:///nowhere")))
        XCTAssertEqual(catalog.ownerNames(of: "com.parent"), ["com.parent", "com.parent.helper"])
    }
}
