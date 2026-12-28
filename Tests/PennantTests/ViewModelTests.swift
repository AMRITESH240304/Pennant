import Foundation
import Testing
@testable import Pennant

/// Stores here are never saved: nothing calls saveNow, and the folder is a throwaway path.
@MainActor
struct ViewModelTests {
    private let store = NoteStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    @Test func addsNotesOnTheAllowedEdge() {
        let model = NotesViewModel(store: store)
        #expect(model.add(mode: .both, displayID: 1).edge == .left)
        let second = model.add(mode: .top, displayID: 1)
        #expect(second.edge == .top && second.color == 1 && model.notes.count == 2)
    }

    @Test func movesOnlyNotesOffForbiddenEdges() {
        let left = Note(edge: .left), right = Note(edge: .right), top = Note(edge: .top)
        [left, right, top].forEach(store.add)
        let model = NotesViewModel(store: store)
        #expect(model.apply(.both) == [top.id])
        #expect(model.notes.map(\.edge) == [.left, .right, .left])
        #expect(model.apply(.both).isEmpty)
        #expect(model.apply(.right) == [left.id, top.id])
    }

    @Test func editsDrawsAndFolds() {
        let note = Note()
        store.add(note)
        let model = NoteViewModel(id: note.id, store: store) {}
        model.title = "T"
        model.text = "b"
        model.isPickingColor = true
        model.pickColor(3)
        #expect(store.notes[0].title == "T" && store.notes[0].text == "b" && store.notes[0].color == 3 && !model.isPickingColor)

        model.pickHouse("stark")
        #expect(store.notes[0].house == "stark" && store.notes[0].color == 3)
        model.pickColor(4)
        #expect(store.notes[0].house == nil && store.notes[0].color == 4)

        model.setDrawing(true)
        model.draw(to: CGPoint(x: 1, y: 1), isNewStroke: true)
        model.draw(to: CGPoint(x: 2, y: 2), isNewStroke: false)
        model.draw(to: CGPoint(x: 3, y: 3), isNewStroke: true)
        #expect(store.notes[0].strokes.map(\.count) == [2, 1])
        model.undoStroke()
        #expect(store.notes[0].strokes.map(\.count) == [2])
        model.setOpen(false)
        #expect(!model.isDrawing)
    }

    @Test func deletesAnEmptyNoteWithoutAsking() {
        let note = Note()
        store.add(note)
        var deleted = false
        NoteViewModel(id: note.id, store: store) { deleted = true }.delete()
        #expect(deleted)
    }
}
