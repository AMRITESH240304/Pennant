import Foundation
import Testing
@testable import Pennant

@MainActor
final class NoteStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    deinit { try? FileManager.default.removeItem(at: folder) }

    @Test func namesNotes() {
        #expect(Note(title: "Sprint 3", text: "one").displayTitle == "Sprint 3")
        #expect(Note(text: "\nbody").displayTitle == "body")
        #expect(Note().displayTitle == "New note")
    }

    /// Notes from before titles existed: first line becomes the title, nothing else changes.
    @Test(arguments: [("Code\n- a\n\n- b", "Code", "- a\n\n- b"), ("One line", "One line", ""), ("", "", "")])
    func readsOldNotes(old: String, title: String, text: String) throws {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Note(text: old))) as? [String: Any])
        json["title"] = nil
        json["strokes"] = nil
        #expect(json["house"] == nil)
        let note = try JSONDecoder().decode(Note.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(note.title == title && note.text == text)
    }

    @Test func savesAndReadsBack() {
        let note = Note(
            title: "Sprint 3", text: "one\ntwo", strokes: [[CGPoint(x: 1, y: 2.5)]], color: 2, house: "stark", edge: .right, y: 0.4,
            displayID: 7, isOpen: true)
        let store = NoteStore(folder: folder)
        #expect(store.isFirstLaunch)
        store.add(note)
        store.saveNow()
        #expect(NoteStore(folder: folder).notes == [note])

        // Deleting every note must not bring the onboarding note back.
        store.delete(note.id)
        store.saveNow()
        #expect(!NoteStore(folder: folder).isFirstLaunch)
    }

    @Test func keepsAFileItCannotRead() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: folder.appending(path: Storage.notesFile))
        let store = NoteStore(folder: folder)
        #expect(store.notes.isEmpty && store.problem != nil)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(files.count == 1 && files[0].hasPrefix("notes.bad-"))
    }
}
