import SwiftUI

/// A window that floats at the screen edge without taking over from the active app.
final class NotePanel: NSPanel {
    /// Returns true if it used the key.
    var onEscape: () -> Bool = { false }
    override var canBecomeKey: Bool { true }

    // Being fullScreenPrimary would let the Enter Full Screen command act on a note.
    override func toggleFullScreen(_ sender: Any?) {}
    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        item.action != #selector(toggleFullScreen) && super.validateUserInterfaceItem(item)
    }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == Interaction.escapeKey, onEscape() { return }
        super.sendEvent(event)
    }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Makes the first click work while another app is active.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
