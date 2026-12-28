#if DEBUG
import Foundation

/// Run with: .build/debug/Pennant --check
@MainActor
func selfCheck() {
    let screen = CGRect(x: 100, y: 50, width: 1000, height: 800)
    precondition(EdgeSnapper.edge(mode: .left, centerX: 1000, screen: screen) == .left)
    precondition(EdgeSnapper.edge(mode: .right, centerX: 110, screen: screen) == .right)
    precondition(EdgeSnapper.edge(mode: .both, centerX: 590, screen: screen) == .left)
    precondition(EdgeSnapper.edge(mode: .both, centerX: 610, screen: screen) == .right)

    precondition(EdgeSnapper.edge(mode: .top, centerX: 110, screen: screen) == .top)

    for edge in [Edge.left, .right, .top] {
        for y in [0, 0.3, 1] {
            let frames = [Layout.folded(edge), Layout.peek(edge), Layout.open(edge)].map {
                EdgeSnapper.frame(edge: edge, y: y, size: $0, screen: screen)
            }
            precondition(frames.allSatisfy(screen.contains))
            precondition(abs(EdgeSnapper.fraction(edge: edge, frame: frames[0], screen: screen) - y) < 0.0001)
            if edge == .top { precondition(frames.allSatisfy { $0.maxY == 850 } && frames[0].midX == frames[1].midX) }
            if edge == .left { precondition(frames.allSatisfy { $0.minX == 100 }) }
            if edge == .right { precondition(frames.allSatisfy { $0.maxX == 1100 }) }
        }
        let outside = CGRect(x: 5000, y: -5000, width: 20, height: 20)
        precondition(EdgeSnapper.fraction(edge: edge, frame: outside, screen: screen) == 1)
    }

    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = NoteStore(folder: folder)
    let note = Note(title: "Sprint 3", text: "one\ntwo", strokes: [[CGPoint(x: 1, y: 2.5)]], color: 2, edge: .right, y: 0.4, displayID: 7, isOpen: true)
    precondition(note.displayTitle == "Sprint 3" && Note(text: "\nbody").displayTitle == "body")
    precondition(Note().displayTitle == "New note")
    // Notes from before titles existed: first line becomes the title, nothing else changes.
    for (old, title, text) in [("Code\n- a\n\n- b", "Code", "- a\n\n- b"), ("One line", "One line", ""), ("", "", "")] {
        var json = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(Note(text: old))) as! [String: Any]
        json["title"] = nil
        json["strokes"] = nil
        let note = try! JSONDecoder().decode(Note.self, from: JSONSerialization.data(withJSONObject: json))
        precondition(note.title == title && note.text == text)
    }
    store.add(note)
    store.saveNow()
    precondition(NoteStore(folder: folder).notes == [note])

    try! Data("not json".utf8).write(to: folder.appending(path: "notes.json"))
    let broken = NoteStore(folder: folder)
    precondition(broken.notes.isEmpty && broken.problem != nil)
    let files = try! FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(files.count == 1 && files[0].hasPrefix("notes.bad-"))
    print("Self-check passed")
}
#endif
