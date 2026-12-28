import SwiftUI

/// Owns the window of one note: where it sits, and how it folds, peeks and drags.
@MainActor
final class NoteWindowController {
    private let model: NoteViewModel
    private let panel = NotePanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?
    private var isDragging = false
    private var animationID = 0
    private var isToggling = false
    private var isHovering = false
    weak var textView: LiveTextView?

    init(_ model: NoteViewModel) {
        self.model = model
        model.window = self
        panel.level = .floating
        // On every desktop, but not over fullscreen apps. Oddly it is fullScreenPrimary that keeps a
        // nonactivating panel out of those; fullScreenNone does not.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenPrimary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.onEscape = { [weak model] in
            guard let model, model.isDrawing else { return false }
            model.setDrawing(false)
            return true
        }
        let host = FirstClickHostingView(rootView: NoteView(model: model))
        host.sizingOptions = []
        panel.contentView = host
        place()
        panel.orderFrontRegardless()
    }

    func close() {
        panel.contentView = nil  // breaks the panel -> view -> model cycle
        panel.close()
    }

    /// Moves the panel to where the saved note says it belongs.
    func place(animated: Bool = false) {
        guard let note = model.note else { return }
        guard let frame = frame(for: note, size: note.isOpen ? Layout.open(note.edge, isHouse: model.house != nil) : Layout.folded(note.edge)) else { return }
        move(to: frame, animated: animated)
    }

    private func frame(for note: Note, size: CGSize) -> NSRect? {
        // Falls back to the main screen while the note's monitor is unplugged.
        guard let screen = NSScreen.screens.first(where: { $0.displayID == note.displayID })
            ?? NSScreen.screens.first else { return nil }
        return EdgeSnapper.frame(
            edge: note.edge, y: note.y, size: size, screen: screen.visibleFrame)
    }

    private func move(to frame: NSRect, animated: Bool) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? Motion.slide : 0
            panel.animator().setFrame(frame, display: true)
        }
    }

    func toggle() {
        guard let note = model.note,
              let folded = frame(for: note, size: Layout.folded(note.edge)),
              let open = frame(for: note, size: Layout.open(note.edge, isHouse: model.house != nil)) else { return }
        let opening = !note.isOpen
        isToggling = true
        animationID += 1
        let current = animationID

        // The window is full size for the whole animation; only its position moves.
        // It hangs from wherever the strip is, so nothing jumps.
        func fullSize(from strip: NSRect) -> NSRect {
            NSRect(
                x: note.edge == .top ? strip.midX - open.width / 2 : open.minX, y: strip.maxY - open.height,
                width: open.width, height: open.height)
        }
        panel.setFrame(fullSize(from: panel.frame), display: true)
        panel.orderFrontRegardless()
        if opening { panel.makeKey() }
        afterResize {
            self.move(to: opening ? open : fullSize(from: folded), animated: true)
            withAnimation(.linear(duration: opening ? Motion.unfold : Motion.fold), completionCriteria: .removed) {
                self.model.setOpen(opening)
            } completion: {
                // A newer click owns the window size now.
                guard self.animationID == current else { return }
                self.isToggling = false
                self.model.isPeeking = false
                self.isHovering = false
                if !self.isDragging { self.place() }
            }
        }
    }

    /// Lets SwiftUI lay out in the resized window first. Otherwise the animation also
    /// slides the strip over from where it sat in the old, smaller window.
    private func afterResize(_ animate: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async { animate() }
    }

    func hover(_ inside: Bool) {
        guard let note = model.note, !note.isOpen, !isToggling, !isDragging, inside != isHovering,
              let folded = frame(for: note, size: inside ? Layout.peek(note.edge) : Layout.folded(note.edge)) else { return }
        isHovering = inside
        animationID += 1
        let current = animationID
        if inside {
            panel.setFrame(folded, display: true)
            panel.orderFrontRegardless()
        }
        afterResize {
            guard self.animationID == current else { return }
            withAnimation(.easeOut(duration: Motion.peek), completionCriteria: .removed) {
                self.model.isPeeking = inside
            } completion: {
                guard self.animationID == current, !inside, !self.isDragging else { return }
                self.place()
            }
        }
    }

    func dragMoved() {
        let mouse = NSEvent.mouseLocation
        guard let start = dragStart else {
            dragStart = (mouse, panel.frame.origin)
            return
        }
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        if !isDragging && hypot(dx, dy) <= Interaction.dragThreshold { return }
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
        let edge = EdgeSnapper.edge(mode: .current, centerX: panel.frame.midX, screen: area)
        model.setPlace(
            edge: edge, y: EdgeSnapper.fraction(edge: edge, frame: panel.frame, screen: area), displayID: screen.displayID)
        model.isPeeking = false
        isHovering = false
        place(animated: true)
    }

    func focusText() { panel.makeFirstResponder(textView) }
    func clearFocus() { panel.makeFirstResponder(nil) }
}
