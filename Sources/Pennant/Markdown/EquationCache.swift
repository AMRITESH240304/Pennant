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
            latex: latex, fontSize: size, textColor: .black,
            labelMode: block ? .display : .text)
        let (error, image, layout) = math.asImage()
        guard error == nil, let image, let layout, image.size.width > 0 else { return nil }
        // Coloured when drawn, as the same equation can be on light and dark notes.
        let tinted = NSImage(size: image.size, flipped: false) { area in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: area)
            MainActor.assumeIsolated { Theme.ink }.setFill()
            area.fill(using: .sourceAtop)
            context.endTransparencyLayer()
            return true
        }
        tinted.cacheMode = .never
        return Entry(image: tinted, descent: layout.descent)
    }
}
