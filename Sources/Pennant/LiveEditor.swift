import AppKit
import SwiftUI

/// Something drawn where Markdown source would be: a bullet, a checkbox, an equation, a picture.
final class Widget: NSObject {
    let size: CGSize
    let descent: CGFloat
    let label: String
    let isCheckbox: Bool
    let draw: @MainActor (CGPoint) -> Void  // given the left end of the baseline

    init(_ label: String, size: CGSize, descent: CGFloat = 0, isCheckbox: Bool = false,
         draw: @escaping @MainActor (CGPoint) -> Void) {
        (self.label, self.size, self.descent, self.isCheckbox, self.draw) = (label, size, descent, isCheckbox, draw)
    }

    @MainActor static func image(_ image: NSImage, _ label: String, size: CGSize, descent: CGFloat, inset: CGFloat = 0) -> Widget {
        Widget(label, size: CGSize(width: size.width + inset, height: size.height), descent: descent) { at in
            image.draw(
                in: NSRect(x: at.x + inset, y: at.y + descent - size.height, width: size.width, height: size.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }

    @MainActor static func text(_ text: String, trailing: CGFloat = 6) -> Widget {
        let string = NSAttributedString(string: text, attributes: [.font: NoteStyle.regular, .foregroundColor: NoteStyle.ink])
        let ascent = NoteStyle.regular.ascender
        return Widget(text, size: CGSize(width: ceil(string.size().width) + trailing, height: 0)) { at in
            string.draw(at: CGPoint(x: at.x, y: at.y - ascent))
        }
    }

    @MainActor static func symbol(_ name: String, _ label: String, isCheckbox: Bool = false) -> Widget {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium)
                .applying(.init(paletteColors: name.hasSuffix(".fill") ? [.white, NoteStyle.ink] : [NoteStyle.ink]))) ?? NSImage()
        return Widget(label, size: CGSize(width: image.size.width + 6, height: 0), isCheckbox: isCheckbox) { at in
            image.draw(
                in: NSRect(x: at.x, y: at.y + 2 - image.size.height, width: image.size.width, height: image.size.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}

/// What is drawn behind a whole line.
final class LineBack: NSObject {
    let bars: [CGFloat], isCode: Bool, isRule: Bool, pad: CGFloat
    init(_ row: Row, isRule: Bool) {
        (bars, isCode, self.isRule, pad) = (row.bars, row.kind == .code, isRule, row.pad)
    }
}

extension NSAttributedString.Key {
    static let hiddenSource = Self("pennant.hidden")
    static let widget = Self("pennant.widget")
    static let lineBack = Self("pennant.lineBack")
    static let noteLink = Self("pennant.link")
}

@MainActor
enum NoteStyle {
    static let size: CGFloat = 15
    static let ink = NSColor(white: 0.12, alpha: 1)
    static let dim = NSColor(white: 0.12, alpha: 0.4)
    static let linkColor = NSColor(red: 0.05, green: 0.25, blue: 0.65, alpha: 1)
    static let regular = font(size, bold: false)

    static func font(_ size: CGFloat, bold: Bool) -> NSFont {
        NSFont(name: bold ? "Noteworthy-Bold" : "Noteworthy-Light", size: size) ?? .systemFont(ofSize: size)
    }

    /// Formats the whole note in place. The text is never changed, only how it looks. Markdown
    /// touching `cursor` keeps its source visible; everything else is hidden or drawn as a widget.
    static func apply(to storage: NSTextStorage, cursor: NSRange?, width: CGFloat) {
        let text = storage.string as NSString
        let (rows, links) = Markdown.rows(storage.string)
        var ranges: [NSRange] = []  // each line without its line break
        var start = 0
        for row in rows.indices {
            let next = text.range(of: "\n", range: NSRange(location: start, length: text.length - start))
            let end = row == rows.count - 1 || next.location == NSNotFound ? text.length : next.location
            ranges.append(NSRange(location: start, length: end - start))
            start = end + 1
        }
        func touches(_ range: NSRange) -> Bool {
            guard let cursor else { return false }
            return cursor.location <= NSMaxRange(range) && NSMaxRange(cursor) >= range.location
        }

        storage.beginEditing()
        for (row, line) in zip(rows, ranges) {
            style(row, line, in: storage, text, links, cursor, width,
                  isOpen: row.group.contains { touches(ranges[$0]) }, touches: touches)
        }
        storage.endEditing()
    }

    private static func style(
        _ row: Row, _ line: NSRange, in storage: NSTextStorage, _ text: NSString, _ links: [String: String],
        _ cursor: NSRange?, _ width: CGFloat, isOpen: Bool, touches: (NSRange) -> Bool
    ) {
        let whole = NSRange(location: line.location, length: min(line.length + 1, text.length - line.location))
        guard whole.length > 0 else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.firstLineHeadIndent = row.pad
        paragraph.headIndent = row.pad
        var font = regular

        func hide(_ range: NSRange) {
            if range.length > 0 { storage.addAttribute(.hiddenSource, value: true, range: range) }
        }
        func base(_ color: NSColor? = nil) {
            storage.setAttributes([
                .font: font, .foregroundColor: color ?? ink, .paragraphStyle: paragraph,
                .lineBack: LineBack(row, isRule: row.kind == .rule && !isOpen),
            ], range: whole)
        }
        /// Shows `widget` in place of `range`. Its first character carries the space, so lines wrap as usual.
        func place(_ widget: Widget, over range: NSRange) {
            let first = text.rangeOfComposedCharacterSequence(at: range.location)
            let glyph = text.substring(with: first).size(withAttributes: [.font: font]).width
            storage.addAttributes([.widget: widget, .foregroundColor: NSColor.clear, .kern: widget.size.width - glyph], range: first)
            hide(NSRange(location: NSMaxRange(first), length: NSMaxRange(range) - NSMaxRange(first)))
        }

        switch row.kind {
        case .code:
            font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            base()
            if !(cursor.map { $0.location < line.location + row.start && isOpen } ?? false) {
                hide(NSRange(location: line.location, length: row.start))
            }
            return
        case .hidden, .mathRest:
            guard !isOpen else { return base(dim) }
            // Shrunk to nothing, so the line takes no room.
            font = .systemFont(ofSize: 1)
            paragraph.maximumLineHeight = 0.5
            base()
            return hide(line)
        case .rule:
            base(dim)
            if !isOpen { storage.addAttribute(.foregroundColor, value: NSColor.clear, range: line) }
            return
        case .math(let latex):
            let room = width - row.pad
            base()
            if let math = MathCache.equation(latex, size: 18, block: true, width: room) {
                guard !isOpen else { return }
                let size = math.image.size
                return place(.image(math.image, latex, size: size, descent: math.descent, inset: max(0, (room - size.width) / 2)), over: line)
            }
            if !isOpen { storage.addAttribute(.foregroundColor, value: NSColor.systemRed, range: line) }
            return
        case .heading(let level):
            font = self.font([22, 19, 17, 16, 15, 14][level - 1], bold: true)
        default: break
        }

        // The line's own marker, such as "# " or "- [ ] ".
        let marker = NSRange(location: line.location, length: row.start)
        let showsMarker = isOpen && cursor.map { $0.location < NSMaxRange(marker) } ?? false
        var widget: Widget?
        switch row.kind {
        case .bullet: widget = .text("•")
        case .number(let number): widget = .text(number)
        case .task(let done): widget = .symbol(done ? "checkmark.square.fill" : "square", done ? "[x]" : "[ ]", isCheckbox: true)
        default: break
        }
        if let widget, !showsMarker { paragraph.headIndent += widget.size.width }
        base()
        if marker.length > 0 {
            if showsMarker {
                storage.addAttribute(.foregroundColor, value: dim, range: marker)
            } else if let widget {
                let space = text.substring(with: marker).prefix { !"-*+0123456789".contains($0) }.utf16.count
                hide(NSRange(location: marker.location, length: space))
                place(widget, over: NSRange(location: marker.location + space, length: marker.length - space))
            } else {
                hide(marker)
            }
        }

        let end = row.end ?? line.length
        let tail = NSRange(location: line.location + end, length: line.length - end)
        if tail.length > 0 {
            if touches(tail) { storage.addAttribute(.foregroundColor, value: dim, range: tail) } else { hide(tail) }
        }
        let words = NSRange(location: NSMaxRange(marker), length: end - row.start)
        if words.length > 0 {
            styleWords(words, in: storage, text, links, font: font, room: width - paragraph.headIndent, touches: touches, place: { place($0, over: $1) })
            if row.kind == .task(done: true) {
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: words)
                storage.enumerateAttribute(.foregroundColor, in: words) { color, range, _ in
                    guard let color = color as? NSColor, color != .clear else { return }
                    storage.addAttribute(.foregroundColor, value: color.withAlphaComponent(0.5), range: range)
                }
            }
        }
    }

    private static func styleWords(
        _ range: NSRange, in storage: NSTextStorage, _ text: NSString, _ links: [String: String], font: NSFont,
        room: CGFloat, touches: (NSRange) -> Bool, place: (Widget, NSRange) -> Void
    ) {
        let source = text.substring(with: range)
        guard let spans = Markdown.spans(source, links) else { return }
        var places: [NSRange] = []
        var at = range.location
        for character in source {
            places.append(NSRange(location: at, length: character.utf16.count))
            at += character.utf16.count
        }

        var i = 0
        while i < spans.count {
            guard spans[i].look != .plain else { i += 1; continue }
            // One unit: styled words together with the Markdown around them.
            let end = spans[i...].firstIndex { $0.look == .plain } ?? spans.count
            let unit = NSRange(location: places[i].location, length: NSMaxRange(places[end - 1]) - places[i].location)
            let isOpen = touches(unit)
            var k = i
            while k < end {
                let span = spans[k], place1 = places[k]
                if span.look == .marker {
                    storage.addAttribute(isOpen ? .foregroundColor : .hiddenSource, value: isOpen ? dim : true, range: place1)
                    k += 1
                    continue
                }
                var stop = k + 1
                if let token = span.token {
                    while stop < end, spans[stop].isInToken, spans[stop].token == nil { stop += 1 }
                    let source = NSRange(location: place1.location, length: NSMaxRange(places[stop - 1]) - place1.location)
                    if case .math(let latex) = token,
                       MathCache.equation(latex, size: font.pointSize, block: false, width: room) == nil {
                        storage.addAttribute(.foregroundColor, value: NSColor.systemRed, range: source)
                    } else if !isOpen {
                        place(widget(token, size: font.pointSize, room: room), source)
                        let address: URL? = if case .image(_, _, let link?) = token { URL(string: link) } else { span.link }
                        if let address { link(address, storage, source) }
                    }
                } else {
                    style(span, storage, place1, font)
                    if !isOpen, let address = span.link { link(address, storage, place1) }
                }
                k = stop
            }
            i = end
        }
    }

    private static func link(_ url: URL, _ storage: NSTextStorage, _ range: NSRange) {
        storage.addAttributes([.noteLink: url, .cursor: NSCursor.pointingHand], range: range)
    }

    private static func style(_ span: Markdown.Span, _ storage: NSTextStorage, _ range: NSRange, _ font: NSFont) {
        if span.intent.contains(.code) {
            storage.addAttributes([
                .font: NSFont.monospacedSystemFont(ofSize: font.pointSize * 0.85, weight: .regular),
                .backgroundColor: NSColor.black.withAlphaComponent(0.08),
            ], range: range)
        } else if span.intent.contains(.stronglyEmphasized) {
            storage.addAttribute(.font, value: self.font(font.pointSize, bold: true), range: range)
        }
        // Noteworthy has no italic, so slant it.
        if span.intent.contains(.emphasized) { storage.addAttribute(.obliqueness, value: 0.22, range: range) }
        if span.intent.contains(.strikethrough) {
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        if span.link != nil {
            storage.addAttributes([.foregroundColor: linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue], range: range)
        }
    }

    private static func widget(_ token: Token, size: CGFloat, room: CGFloat) -> Widget {
        switch token {
        case .math(let latex):
            let math = MathCache.equation(latex, size: size, block: false, width: room)!  // checked by the caller
            return .image(math.image, latex, size: math.image.size, descent: math.descent)
        case .image(let alt, let source, _):
            guard let image = ImageStore.shared.image(source), image.size.width > 0, image.size.height > 0 else {
                return .text("▧ \(alt.isEmpty ? "Image" : alt)", trailing: 0)
            }
            let scale = min(1, room / image.size.width, 200 / image.size.height)
            return .image(image, alt, size: CGSize(width: image.size.width * scale, height: image.size.height * scale), descent: 4)
        }
    }
}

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
        NoteStyle.apply(to: storage, cursor: cursor, width: container.size.width - 2 * container.lineFragmentPadding)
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
            NSColor.black.withAlphaComponent(0.3).setFill()
            for bar in back.bars { NSRect(x: left + bar, y: top, width: 3, height: rect.height).fill(using: .sourceOver) }
            if back.isRule {
                NSRect(x: left + back.pad, y: top + rect.height / 2, width: right - left - back.pad, height: 1.5).fill(using: .sourceOver)
            }
            if back.isCode {
                NSColor.black.withAlphaComponent(0.08).setFill()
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

/// Formats Markdown as it is typed. Only the piece under the cursor shows its source.
final class LiveTextView: NSTextView {
    let note: NoteLayout

    init(width: CGFloat) {
        note = NoteLayout(width: width)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 0), textContainer: note.container)
        isRichText = false
        allowsUndo = true
        drawsBackground = false
        textContainerInset = .zero
        isVerticallyResizable = true
        autoresizingMask = .width
        maxSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        insertionPointColor = NoteStyle.ink
        font = NoteStyle.regular
        // These would rewrite Markdown and LaTeX as they are typed.
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        setAccessibilityLabel("Note text")
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, ImageStore.didLoad] {
            NotificationCenter.default.addObserver(self, selector: #selector(restyle), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc func restyle() {
        guard !hasMarkedText() else { return }  // mid-way through an accent or an input method
        let isTyping = window?.isKeyWindow == true && window?.firstResponder === self
        note.restyle(cursor: isTyping ? selectedRange() : nil)
        typingAttributes = [.font: NoteStyle.regular, .foregroundColor: NoteStyle.ink]
        needsDisplay = true
    }

    override func becomeFirstResponder() -> Bool {
        DispatchQueue.main.async { self.restyle() }
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        DispatchQueue.main.async { self.restyle() }
        return super.resignFirstResponder()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Checkboxes tick and links open; anywhere else puts the cursor there.
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.modifierFlags.intersection([.shift, .command, .option]).isEmpty, let index = character(at: point) {
            if (note.storage.attribute(.widget, at: index, effectiveRange: nil) as? Widget)?.isCheckbox == true {
                return toggleTask(at: index)
            }
            if let url = note.storage.attribute(.noteLink, at: index, effectiveRange: nil) as? URL, url.scheme != nil {
                NSWorkspace.shared.open(url)
                return
            }
        }
        super.mouseDown(with: event)
    }

    /// The character drawn at a point, or nil over empty paper.
    func character(at point: NSPoint) -> Int? {
        guard note.storage.length > 0 else { return nil }
        let glyph = note.manager.glyphIndex(for: point, in: note.container)
        let index = note.manager.characterIndexForGlyph(at: glyph)
        var box = note.manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: note.container)
        if let widget = note.storage.attribute(.widget, at: index, effectiveRange: nil) as? Widget {
            box.size.width = widget.size.width
        }
        return box.contains(point) ? index : nil
    }

    private func toggleTask(at index: Int) {
        let text = string as NSString
        let line = text.lineRange(for: NSRange(location: index, length: 0))
        let box = text.range(of: "[", range: line)
        guard box.location != NSNotFound else { return }
        let mark = NSRange(location: box.location + 1, length: 1)
        let new = text.substring(with: mark) == " " ? "x" : " "
        guard shouldChangeText(in: mark, replacementString: new) else { return }
        note.storage.replaceCharacters(in: mark, with: new)
        didChangeText()
    }

    override func cancelOperation(_ sender: Any?) { window?.makeFirstResponder(nil) }
}

struct LiveEditor: NSViewRepresentable {
    @Binding var text: String
    let controller: PanelController

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? LiveTextView else { return }
            text.wrappedValue = view.string
            view.restyle()
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            // While typing, the text changes first and is styled in textDidChange.
            guard let view = notification.object as? LiveTextView, view.string == text.wrappedValue else { return }
            view.restyle()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = LiveTextView(width: Layout.textSize.width)
        view.string = text
        view.delegate = context.coordinator
        view.minSize = Layout.textSize
        view.restyle()
        controller.textView = view
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.verticalScrollElasticity = .automatic
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let view = scroll.documentView as? LiveTextView, view.string != text, !view.hasMarkedText() else { return }
        view.string = text
        view.restyle()
    }
}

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
