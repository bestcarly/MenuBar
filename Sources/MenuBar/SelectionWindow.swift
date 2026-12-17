import AppKit
import SwiftUI

struct SelectableApp: Identifiable {
    let id: String
    let name: String
    let icon: NSImage
    var isTucked: Bool
}

final class SelectionModel: ObservableObject {
    @Published var apps: [SelectableApp] = []
    var onToggle: (String, Bool) -> Void = { _, _ in }
}

private struct SelectionView: View {
    @ObservedObject var model: SelectionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("勾选的 App 平时不在菜单栏显示图标，点击 MenuBar 图标时临时显示。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(EdgeInsets(top: 14, leading: 16, bottom: 10, trailing: 16))
            if model.apps.isEmpty {
                Text("菜单栏里没有可以收起的 App 图标。")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List($model.apps) { $app in
                    Toggle(isOn: $app.isTucked) {
                        HStack(spacing: 8) {
                            Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                            Text(app.name)
                        }
                    }
                    .onChange(of: app.isTucked) { _, isTucked in model.onToggle(app.id, isTucked) }
                }
            }
        }
        .frame(width: 340, height: 460)
    }
}

final class SelectionWindowController {
    let model = SelectionModel()

    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SelectionView(model: model)))
        window.title = "选择要收起的图标"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }()

    func show(_ apps: [SelectableApp]) {
        model.apps = apps
        // Centered here, not at creation: the window only has its real size once the content is laid out.
        if !window.isVisible {
            window.layoutIfNeeded()
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
