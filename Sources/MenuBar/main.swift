import AppKit

#if DEBUG
if let index = CommandLine.arguments.firstIndex(of: "--probe") {
    DevProbe.run(Array(CommandLine.arguments[(index + 1)...]))
}
#endif

if let index = CommandLine.arguments.firstIndex(of: Watchdog.flag), CommandLine.arguments.count > index + 1,
   let parent = pid_t(CommandLine.arguments[index + 1]) {
    Watchdog.run(parent: parent)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
