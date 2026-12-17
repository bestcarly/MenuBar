import Foundation

private let debugLogging = ProcessInfo.processInfo.environment["MENUBAR_DEBUG"] != nil

func debugLog(_ message: @autoclosure () -> String) {
    guard debugLogging else { return }
    FileHandle.standardError.write(Data("[MenuBar] \(message())\n".utf8))
}
