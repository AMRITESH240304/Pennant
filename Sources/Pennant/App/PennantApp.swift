import SwiftUI

@main
struct PennantApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            Button("New Note") { WindowManager.shared.newNote() }
            EdgeMenu()
            Divider()
            Button("Quit Pennant") { NSApp.terminate(nil) }
        } label: {
            Image(nsImage: Theme.menuBarIcon).accessibilityLabel("Pennant")
        }
        Settings { SettingsView() }
        .commands {
            CommandGroup(after: .appInfo) { EdgeMenu() }
            CommandGroup(replacing: .newItem) {
                Button("New Note") { WindowManager.shared.newNote() }.keyboardShortcut("n")
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        WindowManager.shared.start()
        LoginItem.shared.enableOnFirstLaunch()
    }
    func applicationWillTerminate(_ notification: Notification) { WindowManager.shared.saveNow() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
