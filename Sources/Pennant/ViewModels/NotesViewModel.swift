import Foundation

/// The list of notes: adding, deleting, and keeping them on the allowed edge.
@MainActor
final class NotesViewModel {
    let store: NoteStore
    private var appliedMode: EdgeMode?

    init(store: NoteStore) { self.store = store }

    var notes: [Note] { store.notes }

    func add(title: String = "", text: String = "", mode: EdgeMode, displayID: UInt32) -> Note {
        let count = notes.count
        let note = Note(
            title: title, text: text,
            color: count % Palette.colors.count,
            edge: EdgeSnapper.edge(mode: mode, centerX: -1, screen: .zero),
            y: (0.05 + 0.07 * Double(count)).truncatingRemainder(dividingBy: 0.9),  // below the last one
            displayID: displayID)
        store.add(note)
        return note
    }

    func delete(_ id: UUID) { store.delete(id) }

    /// Moves notes off edges the setting no longer allows, and returns the ones that moved.
    func apply(_ mode: EdgeMode) -> [UUID] {
        guard mode != appliedMode else { return [] }
        appliedMode = mode
        return notes.compactMap { note in
            // In left-and-right mode, notes already on a side stay there.
            let edge = EdgeSnapper.edge(mode: mode, centerX: note.edge == .right ? 1 : -1, screen: .zero)
            guard edge != note.edge else { return nil }
            store.update(note.id) { $0.edge = edge }
            return note.id
        }
    }
}
