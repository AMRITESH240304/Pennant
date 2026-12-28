import ServiceManagement
import Observation
import Foundation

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
        guard Bundle.main.bundlePath.hasPrefix("/Applications/"), !UserDefaults.standard.bool(forKey: Storage.loginItemOffered)
        else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: Storage.loginItemOffered)
        } catch {
            NSLog("Pennant could not turn on launch at login: \(error)")
        }
        refresh()
    }
}
