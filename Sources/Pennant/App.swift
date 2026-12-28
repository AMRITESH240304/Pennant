import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        #if DEBUG
        if CommandLine.arguments.contains("--check") { return selfCheck() }
        #endif
        PennantApp.main()
    }
}

struct PennantApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra("Pennant", systemImage: "flag.fill") {
            Button("New Note") { PanelManager.shared.newNote() }
            EdgeMenu()
            Divider()
            Button("Quit Pennant") { NSApp.terminate(nil) }
        }
        Settings {
            Form {
                EdgePicker().pickerStyle(.radioGroup)
                LoginToggle()
            }
                .padding(24)
                .frame(width: 320)
        }
        .commands {
            CommandGroup(after: .appInfo) { EdgeMenu() }
            CommandGroup(replacing: .newItem) {
                Button("New Note") { PanelManager.shared.newNote() }.keyboardShortcut("n")
            }
        }
    }
}

struct EdgeMenu: View {
    var body: some View {
        Menu("Stick Notes To") {
            EdgePicker().pickerStyle(.inline).labelsHidden()
        }
    }
}

/// PanelManager watches UserDefaults, so changing the value is enough to move the notes.
struct EdgePicker: View {
    @AppStorage(EdgeMode.key) private var mode = EdgeMode.left

    var body: some View {
        Picker("Stick notes to:", selection: $mode) {
            ForEach(EdgeMode.allCases, id: \.self) { Text($0.title).tag($0) }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        PanelManager.shared.start()
        LoginItem.shared.enableOnFirstLaunch()
    }
    func applicationWillTerminate(_ notification: Notification) { PanelManager.shared.saveNow() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
