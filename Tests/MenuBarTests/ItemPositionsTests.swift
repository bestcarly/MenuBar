import XCTest
@testable import MenuBar

final class ItemPositionsTests: XCTestCase {
    /// A larger number is further left: clock, an app, the toggle at 250, another app, a tucked app.
    private let positions = [
        "module:Clock": 0,
        "status:com.example.right::Item-0": 226.5,
        "status:com.example.left::Item-0": 250.5,
        "status:com.example.tucked::Item-0": 470.5,
        "status:com.example.tucked::Item-1": 300.5,
        "status:Tool::Item-0": 505.5,
    ]

    func testFindsTheKeysOfBundlesAndOfBinariesFiledByExecutable() {
        XCTAssertEqual(ItemPositions.keys(ownedBy: ["com.example.tucked"], in: positions),
                       ["status:com.example.tucked::Item-0", "status:com.example.tucked::Item-1"])
        XCTAssertEqual(ItemPositions.keys(ownedBy: ["file:///private/tmp/My%20Build/Tool"], in: positions), ["status:Tool::Item-0"])
        XCTAssertEqual(ItemPositions.keys(ownedBy: ["com.example"], in: positions), [])
    }

    func testGroupsIconsDirectlyLeftOfTheAnchorInTheirOrder() {
        let keys: Set = ["status:com.example.tucked::Item-0", "status:com.example.tucked::Item-1", "status:Tool::Item-0"]
        let grouped = ItemPositions.grouped(positions, keys: keys, fallback: [:], leftOf: 250)
        let order = grouped.sorted { $0.value < $1.value }.map(\.key)
        XCTAssertEqual(order, [
            "module:Clock", "status:com.example.right::Item-0",
            "status:com.example.tucked::Item-1", "status:com.example.tucked::Item-0", "status:Tool::Item-0",
            "status:com.example.left::Item-0",
        ])
        XCTAssertEqual(grouped["status:com.example.left::Item-0"], 250.5)
    }

    func testAnIconWithoutAnEntryIsPlacedByThePositionItsAppAsksFor() {
        let legacy = ["status:com.example.legacy::icon": 400.0]
        let keys: Set = ["status:com.example.tucked::Item-0", "status:com.example.tucked::Item-1", "status:com.example.legacy::icon"]
        let grouped = ItemPositions.grouped(positions, keys: keys, fallback: legacy, leftOf: 250)
        XCTAssertEqual(grouped["status:com.example.tucked::Item-1"], 250.001)
        XCTAssertEqual(grouped["status:com.example.legacy::icon"], 250.002)
        XCTAssertEqual(grouped["status:com.example.tucked::Item-0"], 250.003)
    }

    func testGroupingAgainChangesNothing() {
        let keys: Set = ["status:com.example.tucked::Item-0", "status:com.example.tucked::Item-1"]
        let once = ItemPositions.grouped(positions, keys: keys, fallback: [:], leftOf: 250)
        XCTAssertEqual(ItemPositions.grouped(once, keys: keys, fallback: [:], leftOf: 250), once)
    }
}

final class StraysTests: XCTestCase {
    private func strays(_ wanted: [String: Bool], onBar: Set<String> = [], expected: Set<String> = [], ignoring: Set<String> = []) -> Set<String> {
        AllowListSync.strays(wanted: wanted, onBar: onBar, expected: expected, ignoring: ignoring)
    }

    func testAnIconOnTheBarAlthoughSwitchedOffIsAStray() {
        XCTAssertEqual(strays(["a": false, "b": false], onBar: ["a"]), ["a"])
    }

    func testAMissingIconIsOnlyAStrayIfItsAppIsRunning() {
        XCTAssertEqual(strays(["a": true, "b": true], onBar: [], expected: ["a"]), ["a"])
        XCTAssertEqual(strays(["a": true], onBar: ["a"], expected: ["a"]), [])
    }

    func testAppsKnownNotToReactAreSkipped() {
        XCTAssertEqual(strays(["a": true, "b": false], onBar: ["b"], expected: ["a"], ignoring: ["a", "b"]), [])
    }
}
