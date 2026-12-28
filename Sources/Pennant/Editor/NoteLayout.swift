import AppKit

/// The text system behind a note, used by the editor and by the picture shown while folding.
@MainActor
final class NoteLayout: NSObject, NSLayoutManagerDelegate {
    let storage = NSTextStorage()
    let manager = WidgetLayoutManager()
    let container: NSTextContainer

    init(width: CGFloat) {
        container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        super.init()
        container.lineFragmentPadding = 5
        manager.delegate = self
        manager.addTextContainer(container)
        storage.addLayoutManager(manager)
    }

    func restyle(cursor: NSRange?) {
        NoteStyler.apply(to: storage, cursor: cursor, width: container.size.width - 2 * container.lineFragmentPadding)
    }

    /// Leaves hidden Markdown out of the layout altogether.
    nonisolated func layoutManager(
        _ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
        font: NSFont, forGlyphRange range: NSRange
    ) -> Int {
        guard let storage = manager.textStorage else { return 0 }
        var changed = Array(UnsafeBufferPointer(start: properties, count: range.length))
        var isChanged = false
        for i in 0..<range.length
        where storage.attribute(.hiddenSource, at: characterIndexes[i], effectiveRange: nil) != nil {
            changed[i] = .null
            isChanged = true
        }
        guard isChanged else { return 0 }
        manager.setGlyphs(glyphs, properties: changed, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
        return range.length
    }

    /// Makes lines tall enough for the equations and pictures on them.
    nonisolated func layoutManager(
        _ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer, forGlyphRange range: NSRange
    ) -> Bool {
        var above = baselineOffset.pointee, below = rect.pointee.height - above
        manager.textStorage?.enumerateAttribute(
            .widget, in: manager.characterRange(forGlyphRange: range, actualGlyphRange: nil)
        ) { value, _, _ in
            guard let widget = value as? Widget, widget.size.height > 0 else { return }
            above = max(above, widget.size.height - widget.descent + 3)
            below = max(below, widget.descent + 3)
        }
        guard above + below > rect.pointee.height else { return false }
        baselineOffset.pointee = above
        rect.pointee.size.height = above + below
        used.pointee.size.height = above + below
        return true
    }
}

final class WidgetLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange range: NSRange, at origin: NSPoint) {
        enumerateLineFragments(forGlyphRange: range) { rect, _, container, glyphs, _ in
            let character = self.characterIndexForGlyph(at: glyphs.location)
            guard let back = self.textStorage?.attribute(.lineBack, at: character, effectiveRange: nil) as? LineBack else { return }
            let left = origin.x + container.lineFragmentPadding, top = origin.y + rect.minY
            let right = origin.x + container.size.width - container.lineFragmentPadding
            MainActor.assumeIsolated { Theme.line }.setFill()
            for bar in back.bars { NSRect(x: left + bar, y: top, width: 3, height: rect.height).fill(using: .sourceOver) }
            if back.isRule {
                NSRect(x: left + back.pad, y: top + rect.height / 2, width: right - left - back.pad, height: 1.5).fill(using: .sourceOver)
            }
            if back.isCode {
                MainActor.assumeIsolated { Theme.codeBack }.setFill()
                NSRect(x: left + back.pad - 4, y: top, width: right - left - back.pad + 8, height: rect.height).fill(using: .sourceOver)
            }
        }
        super.drawBackground(forGlyphRange: range, at: origin)
    }

    override func drawGlyphs(forGlyphRange range: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: range, at: origin)
        let characters = characterRange(forGlyphRange: range, actualGlyphRange: nil)
        textStorage?.enumerateAttribute(.widget, in: characters) { value, range, _ in
            guard let widget = value as? Widget else { return }
            let baseline = self.baseline(ofCharacterAt: range.location)
            MainActor.assumeIsolated { widget.draw(CGPoint(x: origin.x + baseline.x, y: origin.y + baseline.y)) }
        }
    }

    func baseline(ofCharacterAt index: Int) -> CGPoint {
        let glyph = glyphIndexForCharacter(at: index)
        let line = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil), at = location(forGlyphAt: glyph)
        return CGPoint(x: line.minX + at.x, y: line.minY + at.y)
    }
}
