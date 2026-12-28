import AppKit
import Observation

@MainActor @Observable
final class NoteStore {
    private(set) var notes: [Note] = []
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var pendingSave: DispatchWorkItem?
    @ObservationIgnored private var canSave = true
    @ObservationIgnored private(set) var problem: String?

    static var defaultFolder: URL {
        .applicationSupportDirectory.appending(path: "Pennant")
    }

    init(folder: URL) {
        file = folder.appending(path: "notes.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            notes = try JSONDecoder().decode([Note].self, from: Data(contentsOf: file))
        } catch {
            // Never overwrite notes we could not read.
            let backup = folder.appending(path: "notes.bad-\(Int(Date().timeIntervalSince1970)).json")
            do {
                try FileManager.default.moveItem(at: file, to: backup)
                problem = "Your saved notes could not be read. They were kept at \(backup.path)."
            } catch {
                canSave = false
                problem = "Your saved notes could not be read, so changes will not be saved. File: \(file.path)"
            }
        }
    }

    func note(_ id: UUID) -> Note? { notes.first { $0.id == id } }

    func add(_ note: Note) {
        notes.append(note)
        scheduleSave()
    }

    func update(_ id: UUID, _ change: (inout Note) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        change(&notes[i])
        scheduleSave()
    }

    func delete(_ id: UUID) {
        notes.removeAll { $0.id == id }
        scheduleSave()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    func saveNow() {
        guard pendingSave != nil, canSave else { return }
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(notes).write(to: file, options: .atomic)
        } catch {
            showAlert("Pennant could not save your notes", error.localizedDescription)
        }
    }
}

@MainActor
func showAlert(_ title: String, _ detail: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    NSApp.activate()
    alert.runModal()
}
