import AppKit

/// The formatted note as a picture, for the cloth while it rolls.
@MainActor
enum NotePicture {
    private static var pictures: [String: NSImage] = [:]
    private static var observer: NSObjectProtocol?

    static func of(_ text: String, isHouse: Bool, isDark: Bool) -> NSImage {
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: ImageStore.didLoad, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { pictures.removeAll() }
            }
        }
        let key = "\(isHouse)|\(isDark)|\(text)"
        if let known = pictures[key] { return known }
        if pictures.count > 30 { pictures.removeAll() }
        let note = NoteLayout(width: Layout.textWidth)
        note.storage.setAttributedString(NSAttributedString(string: text))
        note.restyle(cursor: nil)
        let picture = NSImage(size: Layout.textSize(isHouse: isHouse), flipped: true) { area in
            MainActor.assumeIsolated {
                NSAppearance(named: isDark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
                    let glyphs = note.manager.glyphRange(forBoundingRect: area, in: note.container)
                    note.manager.drawBackground(forGlyphRange: glyphs, at: .zero)
                    note.manager.drawGlyphs(forGlyphRange: glyphs, at: .zero)
                }
            }
            return true
        }
        pictures[key] = picture
        return picture
    }
}
