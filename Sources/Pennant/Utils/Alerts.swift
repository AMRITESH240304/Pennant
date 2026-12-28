import AppKit

@MainActor
func showAlert(_ title: String, _ detail: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    NSApp.activate()
    alert.runModal()
}

@MainActor
func confirmDelete(_ name: String) -> Bool {
    let alert = NSAlert()
    alert.messageText = "Delete “\(name)”?"
    alert.informativeText = "You can't undo this."
    alert.addButton(withTitle: "Delete").hasDestructiveAction = true
    alert.addButton(withTitle: "Cancel")
    NSApp.activate()
    return alert.runModal() == .alertFirstButtonReturn
}
