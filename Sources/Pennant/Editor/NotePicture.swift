import AppKit

/// The formatted note as a picture, for the strips while folding.
@MainActor
enum NotePicture {
    private static var pictures: [String: NSImage] = [:]
    private static var observer: NSObjectProtocol?

    static func of(_ text: String) -> NSImage {
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: ImageStore.didLoad, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { pictures.removeAll() }
            }
        }
        if let known = pictures[text] { return known }
        if pictures.count > 30 { pictures.removeAll() }
        let note = NoteLayout(width: Layout.textSize.width)
        note.storage.setAttributedString(NSAttributedString(string: text))
        note.restyle(cursor: nil)
        let picture = NSImage(size: Layout.textSize, flipped: true) { area in
            MainActor.assumeIsolated {
                let glyphs = note.manager.glyphRange(forBoundingRect: area, in: note.container)
                note.manager.drawBackground(forGlyphRange: glyphs, at: .zero)
                note.manager.drawGlyphs(forGlyphRange: glyphs, at: .zero)
            }
            return true
        }
        pictures[text] = picture
        return picture
    }
}
