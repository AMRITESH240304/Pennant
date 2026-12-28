import AppKit

@MainActor
enum NoteStyler {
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
        var font = Theme.regular

        func hide(_ range: NSRange) {
            if range.length > 0 { storage.addAttribute(.hiddenSource, value: true, range: range) }
        }
        func base(_ color: NSColor? = nil) {
            storage.setAttributes([
                .font: font, .foregroundColor: color ?? Theme.ink, .paragraphStyle: paragraph,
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
            font = .monospacedSystemFont(ofSize: Theme.codeSize, weight: .regular)
            base()
            if !(cursor.map { $0.location < line.location + row.start && isOpen } ?? false) {
                hide(NSRange(location: line.location, length: row.start))
            }
            return
        case .hidden, .mathRest:
            guard !isOpen else { return base(Theme.dim) }
            // Shrunk to nothing, so the line takes no room.
            font = .systemFont(ofSize: 1)
            paragraph.maximumLineHeight = 0.5
            base()
            return hide(line)
        case .rule:
            base(Theme.dim)
            if !isOpen { storage.addAttribute(.foregroundColor, value: NSColor.clear, range: line) }
            return
        case .math(let latex):
            let room = width - row.pad
            base()
            if let math = EquationCache.equation(latex, size: Theme.equationSize, block: true, width: room) {
                guard !isOpen else { return }
                let size = math.image.size
                return place(.image(math.image, latex, size: size, descent: math.descent, inset: max(0, (room - size.width) / 2)), over: line)
            }
            if !isOpen { storage.addAttribute(.foregroundColor, value: NSColor.systemRed, range: line) }
            return
        case .heading(let level):
            font = Theme.font(Theme.headingSizes[level - 1], bold: true)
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
                storage.addAttribute(.foregroundColor, value: Theme.dim, range: marker)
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
            if touches(tail) { storage.addAttribute(.foregroundColor, value: Theme.dim, range: tail) } else { hide(tail) }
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
                    storage.addAttribute(isOpen ? .foregroundColor : .hiddenSource, value: isOpen ? Theme.dim : true, range: place1)
                    k += 1
                    continue
                }
                var stop = k + 1
                if let token = span.token {
                    while stop < end, spans[stop].isInToken, spans[stop].token == nil { stop += 1 }
                    let source = NSRange(location: place1.location, length: NSMaxRange(places[stop - 1]) - place1.location)
                    if case .math(let latex) = token,
                       EquationCache.equation(latex, size: font.pointSize, block: false, width: room) == nil {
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
                .backgroundColor: Theme.codeBack,
            ], range: range)
        } else if span.intent.contains(.stronglyEmphasized) {
            storage.addAttribute(.font, value: Theme.font(font.pointSize, bold: true), range: range)
        }
        if span.intent.contains(.emphasized) { storage.addAttribute(.obliqueness, value: Theme.slant, range: range) }
        if span.intent.contains(.strikethrough) {
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        if span.link != nil {
            storage.addAttributes([.foregroundColor: Theme.link, .underlineStyle: NSUnderlineStyle.single.rawValue], range: range)
        }
    }

    private static func widget(_ token: Token, size: CGFloat, room: CGFloat) -> Widget {
        switch token {
        case .math(let latex):
            let math = EquationCache.equation(latex, size: size, block: false, width: room)!  // checked by the caller
            return .image(math.image, latex, size: math.image.size, descent: math.descent)
        case .image(let alt, let source, _):
            guard let image = ImageStore.shared.image(source), image.size.width > 0, image.size.height > 0 else {
                return .text("▧ \(alt.isEmpty ? "Image" : alt)", trailing: 0)
            }
            let scale = min(1, room / image.size.width, Layout.maxImageHeight / image.size.height)
            return .image(image, alt, size: CGSize(width: image.size.width * scale, height: image.size.height * scale), descent: 4)
        }
    }
}
