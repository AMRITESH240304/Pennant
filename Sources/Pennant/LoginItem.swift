import ServiceManagement
import SwiftUI

@MainActor @Observable
final class LoginItem {
    static let shared = LoginItem()

    private(set) var isOn = SMAppService.mainApp.status == .enabled

    /// System Settings can change this too, so re-read it whenever it is shown.
    func refresh() { isOn = SMAppService.mainApp.status == .enabled }

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            showAlert("Pennant could not change launch at login", error.localizedDescription)
        }
        refresh()
    }

    /// On by default: turned on once, the first time the installed app runs, then left to the user.
    func enableOnFirstLaunch() {
        let key = "loginItemOffered"
        guard Bundle.main.bundlePath.hasPrefix("/Applications/"), !UserDefaults.standard.bool(forKey: key)
        else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: key)
        } catch {
            NSLog("Pennant could not turn on launch at login: \(error)")
        }
        refresh()
    }
}

struct LoginToggle: View {
    var body: some View {
        Toggle("Open Pennant at login", isOn: Binding(
            get: { LoginItem.shared.isOn }, set: { LoginItem.shared.set($0) }))
            .onAppear { LoginItem.shared.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                LoginItem.shared.refresh()
            }
    }
}
