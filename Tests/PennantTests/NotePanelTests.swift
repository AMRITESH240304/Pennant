import AppKit
import Testing
@testable import Pennant

@MainActor
struct NotePanelTests {
    @Test func cannotGoFullscreen() {
        let panel = NotePanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenPrimary]
        let item = NSMenuItem(title: "", action: #selector(NSWindow.toggleFullScreen), keyEquivalent: "")
        #expect(!panel.validateUserInterfaceItem(item))
        panel.toggleFullScreen(nil)
        #expect(!panel.styleMask.contains(.fullScreen))
    }
}
