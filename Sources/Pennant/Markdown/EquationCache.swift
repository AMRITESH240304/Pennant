import AppKit
import SwiftMath

/// Equations drawn from LaTeX, kept in memory.
@MainActor
enum EquationCache {
    struct Entry {
        let image: NSImage
        let descent: CGFloat
    }
    private static var entries: [String: Entry?] = [:]

    /// Nil when the LaTeX cannot be read; the caller shows the source instead.
    static func equation(_ latex: String, size: CGFloat, block: Bool, width limit: CGFloat = 200) -> Entry? {
        let key = "\(size)|\(block)|\(limit)|\(latex)"
        if let known = entries[key] { return known }
        if entries.count > 500 { entries.removeAll() }
        var entry = draw(latex, size: size, block: block)
        // Shrink anything wider than the note.
        if let width = entry?.image.size.width, width > limit {
            entry = draw(latex, size: size * limit / width * 0.98, block: block)
        }
        entries[key] = .some(entry)
        return entry
    }

    private static func draw(_ latex: String, size: CGFloat, block: Bool) -> Entry? {
        var math = MathImage(
            latex: latex, fontSize: size, textColor: Theme.ink,
            labelMode: block ? .display : .text)
        let (error, image, layout) = math.asImage()
        guard error == nil, let image, let layout, image.size.width > 0 else { return nil }
        return Entry(image: image, descent: layout.descent)
    }
}
