import AppKit

/// Keeps one window per note.
@MainActor
final class WindowManager {
    static let shared = WindowManager()

    private let model = NotesViewModel(store: NoteStore(folder: Storage.folder))
    private var windows: [UUID: NoteWindowController] = [:]

    func start() {
        applyEdgeMode()
        model.notes.forEach(show)
        let center = NotificationCenter.default
        center.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { WindowManager.shared.applyEdgeMode() }
        }
        center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { WindowManager.shared.windows.values.forEach { $0.place() } }
        }
        if let problem = model.store.problem {
            showAlert("Pennant could not open your notes", problem)
        } else if model.store.isFirstLaunch {
            newNote(title: Onboarding.title, text: Onboarding.text)
        } else if model.notes.isEmpty {
            newNote()
        }
    }

    func newNote(title: String = "", text: String = "") {
        let note = model.add(title: title, text: text, mode: .current, displayID: NSScreen.main?.displayID ?? 0)
        show(note)
        // Unfold on the next pass, once the folded tab is on screen.
        DispatchQueue.main.async { self.windows[note.id]?.toggle() }
    }

    func saveNow() { model.store.saveNow() }

    private func show(_ note: Note) {
        windows[note.id] = NoteWindowController(NoteViewModel(id: note.id, store: model.store) { [weak self] in
            self?.windows.removeValue(forKey: note.id)?.close()
            self?.model.delete(note.id)
        })
    }

    private func applyEdgeMode() {
        for id in model.apply(.current) { windows[id]?.place(animated: true) }
    }
}
