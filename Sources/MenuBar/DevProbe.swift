#if DEBUG
import Foundation

/// Development aid, compiled into debug builds only (`scripts/build-app.sh --debug`).
///
/// The two preference domains this app works on can only be read with Full Disk Access, which a terminal
/// usually lacks. This runs `/usr/bin/defaults` on one of them with the app's own permission, so that the
/// system's state can be inspected and edited from scripts:
///
///     open -n -W dist/MenuBar.app --args --probe <output file> <input file or -> <defaults arguments…>
///
/// `@switches` and `@positions` in the arguments stand for the two domains; no other domain can be reached.
enum DevProbe {
    static func run(_ arguments: [String]) -> Never {
        let domains = ["@switches": AllowList.domain.path, "@positions": ItemPositions.domain.path]
        guard arguments.count >= 3, arguments.dropFirst(2).filter({ domains[$0] != nil }).count == 1 else { exit(64) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = arguments.dropFirst(2).map { domains[$0] ?? $0 }
        FileManager.default.createFile(atPath: arguments[0], contents: nil)
        process.standardOutput = FileHandle(forWritingAtPath: arguments[0])
        process.standardInput = arguments[1] == "-" ? FileHandle.nullDevice : FileHandle(forReadingAtPath: arguments[1])
        do { try process.run() } catch { exit(70) }
        process.waitUntilExit()
        exit(process.terminationStatus)
    }
}
#endif
