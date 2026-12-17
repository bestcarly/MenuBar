import Foundation

/// A preference domain addressed by the path of its property list, read and written through
/// `/usr/bin/defaults`. `MenuBarAgent` reacts at once to a domain imported that way, and `defaults` knows
/// how to reach the group containers these domains live in, which takes Full Disk Access.
struct PreferenceDomain {
    enum Failure: Error { case noAccess, defaultsFailed(Int32) }

    let path: String

    var isReadable: Bool {
        (try? FileHandle(forReadingFrom: URL(fileURLWithPath: path + ".plist")).close()) != nil
    }

    func export() throws -> [String: Any] {
        guard isReadable else { throw Failure.noAccess }
        let output = try runDefaults(["export", path, "-"], input: nil)
        return try PropertyListSerialization.propertyList(from: output, format: nil) as? [String: Any] ?? [:]
    }

    func replace(with contents: [String: Any]) throws {
        let input = try PropertyListSerialization.data(fromPropertyList: contents, format: .xml, options: 0)
        _ = try runDefaults(["import", path, "-"], input: input)
    }

    private func runDefaults(_ arguments: [String], input: Data?) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = arguments
        let stdout = Pipe(), stdin = Pipe()
        process.standardOutput = stdout
        process.standardInput = stdin
        try process.run()
        if let input { stdin.fileHandleForWriting.write(input) }
        stdin.fileHandleForWriting.closeFile()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.defaultsFailed(process.terminationStatus) }
        return output
    }
}
