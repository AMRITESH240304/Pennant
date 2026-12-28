import SwiftUI

final class NotePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Makes the first click work while another app is active.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NSScreen {
    var displayID: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

/// Owns the window of one note.
@MainActor @Observable
final class PanelController {
    let id: UUID
    private let store: NoteStore
    private let onDelete: () -> Void
    private let panel = NotePanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    @ObservationIgnored private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    @ObservationIgnored private var isDragging = false
    @ObservationIgnored private var animationID = 0
    @ObservationIgnored private var isToggling = false
    /// The pointer is over the folded strip, so it slides out to show the title.
    private(set) var isPeeking = false
    var isDrawing = false

    init(id: UUID, store: NoteStore, onDelete: @escaping () -> Void) {
        self.id = id
        self.store = store
        self.onDelete = onDelete
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let host = FirstClickHostingView(rootView: NoteView(store: store, controller: self))
        host.sizingOptions = []
        panel.contentView = host
        place()
        panel.orderFrontRegardless()
    }

    func close() {
        panel.contentView = nil  // breaks the panel -> view -> controller cycle
        panel.close()
    }

    /// Moves the panel to where the saved note says it belongs.
    func place(animated: Bool = false) {
        guard let note = store.note(id) else { return }
        guard let frame = frame(for: note, size: note.isOpen ? Layout.open : Layout.folded) else { return }
        move(to: frame, animated: animated)
    }

    private func frame(for note: Note, size: CGSize) -> NSRect? {
        // Falls back to the main screen while the note's monitor is unplugged.
        guard let screen = NSScreen.screens.first(where: { $0.displayID == note.displayID })
            ?? NSScreen.screens.first else { return nil }
        return EdgeSnapper.frame(
            edge: note.edge, y: note.y, size: size, screen: screen.visibleFrame,
            foldedHeight: Layout.folded.height)
    }

    private func move(to frame: NSRect, animated: Bool) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.25 : 0
            panel.animator().setFrame(frame, display: true)
        }
    }

    func toggle() {
        guard let note = store.note(id),
              let folded = frame(for: note, size: Layout.folded),
              let open = frame(for: note, size: Layout.open) else { return }
        let opening = !note.isOpen
        isToggling = true
        animationID += 1
        let current = animationID

        // The window is full size for the whole animation; only its position moves.
        let top = panel.frame.maxY
        panel.setFrame(
            NSRect(x: open.minX, y: top - open.height, width: open.width, height: open.height), display: true)
        panel.orderFrontRegardless()
        if opening { panel.makeKey() }
        var target = open
        if !opening { target.origin.y = folded.maxY - open.height }
        move(to: target, animated: true)

        withAnimation(.easeInOut(duration: 0.45), completionCriteria: .removed) {
            store.update(id) { $0.isOpen = opening }
        } completion: { [weak self] in
            // A newer click owns the window size now.
            guard let self, self.animationID == current else { return }
            self.isToggling = false
            self.isPeeking = false
            if !self.isDragging { self.place() }
        }
    }

    func hover(_ inside: Bool) {
        guard let note = store.note(id), !note.isOpen, !isToggling, !isDragging, inside != isPeeking,
              let folded = frame(for: note, size: inside ? Layout.peek : Layout.folded) else { return }
        animationID += 1
        let current = animationID
        if inside {
            panel.setFrame(folded, display: true)
            panel.orderFrontRegardless()
        }
        withAnimation(.easeOut(duration: 0.18), completionCriteria: .removed) {
            isPeeking = inside
        } completion: { [weak self] in
            guard let self, self.animationID == current, !inside, !self.isDragging else { return }
            self.place()
        }
    }

    func dragMoved() {
        let mouse = NSEvent.mouseLocation
        guard let start = dragStart else {
            dragStart = (mouse, panel.frame.origin)
            return
        }
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        if !isDragging && hypot(dx, dy) <= 4 { return }
        isDragging = true
        panel.setFrameOrigin(NSPoint(x: start.origin.x + dx, y: start.origin.y + dy))
    }

    func dragEnded() {
        let wasDragging = isDragging
        dragStart = nil
        isDragging = false
        guard wasDragging else { return toggle() }

        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? panel.screen else { return place() }
        let area = screen.visibleFrame
        store.update(id) {
            $0.displayID = screen.displayID
            $0.edge = EdgeSnapper.edge(mode: .current, centerX: panel.frame.midX, screen: area)
            $0.y = EdgeSnapper.fraction(
                top: panel.frame.maxY, screen: area, foldedHeight: Layout.folded.height)
        }
        isPeeking = false
        place(animated: true)
    }

    func setColor(_ color: Int) { store.update(id) { $0.color = color } }

    func delete() {
        guard let note = store.note(id) else { return }
        if !note.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Delete “\(note.displayTitle)”?"
            alert.informativeText = "You can't undo this."
            alert.addButton(withTitle: "Delete").hasDestructiveAction = true
            alert.addButton(withTitle: "Cancel")
            NSApp.activate()
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        onDelete()
    }
}

/// Keeps one panel per note.
@MainActor
final class PanelManager {
    static let shared = PanelManager()

    private let store = NoteStore(folder: NoteStore.defaultFolder)
    private var panels: [UUID: PanelController] = [:]
    private var appliedMode: EdgeMode?

    func start() {
        applyEdgeMode()
        store.notes.forEach(show)
        let center = NotificationCenter.default
        center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PanelManager.shared.applyEdgeMode() }
        }
        center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { PanelManager.shared.panels.values.forEach { $0.place() } }
        }
        if let problem = store.problem {
            showAlert("Pennant could not open your notes", problem)
        } else if store.notes.isEmpty {
            newNote()
        }
    }

    func newNote() {
        let count = store.notes.count
        let note = Note(
            color: count % palette.count,
            edge: EdgeMode.current == .right ? .right : .left,
            y: (0.05 + 0.07 * Double(count)).truncatingRemainder(dividingBy: 0.9),
            displayID: NSScreen.main?.displayID ?? 0)
        store.add(note)
        show(note)
        // Unfold on the next pass, once the folded tab is on screen.
        DispatchQueue.main.async { self.panels[note.id]?.toggle() }
    }

    func saveNow() { store.saveNow() }

    private func show(_ note: Note) {
        panels[note.id] = PanelController(id: note.id, store: store) { [weak self] in
            self?.panels.removeValue(forKey: note.id)?.close()
            self?.store.delete(note.id)
        }
    }

    private func applyEdgeMode() {
        let mode = EdgeMode.current
        guard mode != appliedMode else { return }
        appliedMode = mode
        guard mode != .both else { return }
        let edge: Edge = mode == .left ? .left : .right
        for note in store.notes where note.edge != edge {
            store.update(note.id) { $0.edge = edge }
            panels[note.id]?.place(animated: true)
        }
    }
}
