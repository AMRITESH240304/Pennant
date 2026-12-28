import Foundation
import Observation

/// Everything one note's view shows and does. The window it lives in handles moving and folding.
@MainActor @Observable
final class NoteViewModel {
    let id: UUID
    private let store: NoteStore
    private let onDelete: () -> Void
    @ObservationIgnored weak var window: NoteWindowController?

    /// The pointer is over the folded strip, so it slides out to show the title.
    var isPeeking = false
    private(set) var isDrawing = false
    var isPickingColor = false

    init(id: UUID, store: NoteStore, onDelete: @escaping () -> Void) {
        self.id = id
        self.store = store
        self.onDelete = onDelete
    }

    /// Nil once the note is deleted.
    var note: Note? { store.note(id) }
    var house: House? { note?.house.flatMap { HouseStore.shared.house($0) } }

    var title: String {
        get { note?.title ?? "" }
        set { store.update(id) { $0.title = newValue } }
    }
    var text: String {
        get { note?.text ?? "" }
        set { store.update(id) { $0.text = newValue } }
    }

    // MARK: Folding and moving

    func toggle() { window?.toggle() }
    func hover(_ inside: Bool) { window?.hover(inside) }
    func dragMoved() { window?.dragMoved() }
    func dragEnded() { window?.dragEnded() }

    func setOpen(_ isOpen: Bool) {
        store.update(id) { $0.isOpen = isOpen }
        isDrawing = false
        isPickingColor = false
    }

    func setPlace(edge: Edge, y: Double, displayID: UInt32) {
        store.update(id) { ($0.edge, $0.y, $0.displayID) = (edge, y, displayID) }
    }

    // MARK: Editing

    func focusText() { window?.focusText() }

    func pickColor(_ color: Int) {
        store.update(id) { ($0.color, $0.house) = (color, nil) }
        isPickingColor = false
        window?.place()  // houses are taller
    }

    func pickHouse(_ name: String) {
        store.update(id) { $0.house = name }
        isPickingColor = false
        window?.place()
    }

    func delete() {
        guard let note, note.isEmpty || confirmDelete(note.displayTitle) else { return }
        onDelete()
    }

    // MARK: Drawing

    func setDrawing(_ on: Bool) {
        isDrawing = on
        if on { window?.clearFocus() } else { window?.focusText() }
    }

    func draw(to point: CGPoint, isNewStroke: Bool) {
        store.update(id) {
            if isNewStroke || $0.strokes.isEmpty {
                $0.strokes.append([point])
            } else {
                $0.strokes[$0.strokes.count - 1].append(point)
            }
        }
    }

    func undoStroke() { store.update(id) { _ = $0.strokes.popLast() } }
}
