import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            EdgePicker().pickerStyle(.radioGroup)
            LoginToggle()
        }
        .padding(24)
        .frame(width: 320)
    }
}

struct EdgeMenu: View {
    var body: some View {
        Menu("Stick Notes To") {
            EdgePicker().pickerStyle(.inline).labelsHidden()
        }
    }
}

/// WindowManager watches UserDefaults, so changing the value is enough to move the notes.
struct EdgePicker: View {
    @AppStorage(Storage.edgeMode) private var mode = EdgeMode.left

    var body: some View {
        Picker("Stick notes to:", selection: $mode) {
            ForEach(EdgeMode.allCases, id: \.self) { Text($0.title).tag($0) }
        }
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
