import SwiftMath
import SwiftUI

/// One piece of a note. Every source line is its own row, so a note keeps the line breaks it was typed with.
indirect enum Block: Equatable {
    case text(String)
    case heading(Int, String)
    case item(marker: String, String)
    case task(done: Bool, line: Int, String)
    case nested([Block])  // whatever is indented under a list item
    case quote([Block])
    case rule
    case code(String)
    case math(String)
    case image(alt: String, source: String, link: String?)
}

enum Markdown {
    private struct Line {
        let number: Int  // in the whole note, so a nested checkbox can still be ticked
        var text: String
        var trimmed: String { text.trimmingCharacters(in: .whitespaces) }
        var isBlank: Bool { trimmed.isEmpty }
        var indent: Int { text.prefix { $0 == " " }.count }
    }

    static func blocks(_ source: String) -> [Block] {
        var links: [String: String] = [:]
        var lines: [Line] = []
        for (number, raw) in source.components(separatedBy: "\n").enumerated() {
            if let m = raw.firstMatch(
                of: #/^ {0,3}\[([^\]]+)\]:\s+(<[^>]+>|\S+)(?:\s+(?:"[^"]*"|'[^']*'|\([^)]*\)))?\s*$/#) {
                links[m.1.lowercased()] = String(m.2)
                continue
            }
            // Tabs count as four spaces where they set the structure.
            let lead = raw.prefix { $0 == " " || $0 == "\t" }
            lines.append(Line(
                number: number, text: String(lead).replacing("\t", with: "    ") + String(raw.dropFirst(lead.count))))
        }
        return blocks(lines, links)
    }

    private static func blocks(_ lines: [Line], _ links: [String: String]) -> [Block] {
        var result: [Block] = []
        var count: Int?  // number of the last item, while inside a numbered list
        var i = 0

        func resolved(_ text: some StringProtocol) -> String { resolveLinks(String(text), links) }

        /// Everything indented under the list item on line `i`, with that indent removed.
        func children(of item: Line) -> [Line] {
            var end = i + 1
            for k in lines.indices[(i + 1)...] where !lines[k].isBlank {
                guard lines[k].indent >= item.indent + 2 else { break }
                end = k + 1
            }
            let found = lines[(i + 1)..<end]
            guard let first = found.first(where: { !$0.isBlank }) else { return [] }
            let cut = item.indent + min(first.indent - item.indent, 4)
            return found.map { Line(number: $0.number, text: String($0.text.dropFirst(min(cut, $0.indent)))) }
        }

        while i < lines.count {
            let line = lines[i], text = line.text, trimmed = line.trimmed
            let previousCount = count
            if !line.isBlank { count = nil }

            if let fence = ["```", "~~~"].first(where: trimmed.hasPrefix),
               let end = lines[(i + 1)...].firstIndex(where: { $0.trimmed == fence }) {
                result += lines[(i + 1)..<end].map { .code($0.text) }
                i = end
            } else if let (latex, end) = displayMath(lines, i) {
                result.append(.math(latex))
                i = end
            } else if line.indent >= 4, !line.isBlank, i == 0 || lines[i - 1].isBlank {
                var end = i
                for k in lines.indices[i...] where !lines[k].isBlank {
                    guard lines[k].indent >= 4 else { break }
                    end = k
                }
                result += lines[i...end].map { .code(String($0.text.dropFirst(4))) }
                i = end
            } else if let m = trimmed.firstMatch(of: #/^(#{1,6})\s+(.+?)(?:\s+#+)?$/#) {
                result.append(.heading(m.1.count, resolved(m.2)))
            } else if trimmed.contains(#/^(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/#) {
                result.append(.rule)
            } else if trimmed.hasPrefix(">") {
                let end = lines[i...].firstIndex { !$0.trimmed.hasPrefix(">") } ?? lines.count
                result.append(.quote(blocks(lines[i..<end].map {
                    let inside = $0.trimmed.dropFirst()
                    return Line(number: $0.number, text: String(inside.hasPrefix(" ") ? inside.dropFirst() : inside))
                }, links)))
                i = end - 1
            } else if let m = trimmed.firstMatch(of: #/^(?:[-*+]|(\d{1,9})([.)]))\s+(?:\[([ xX])\]\s+)?(.+)$/#) {
                if let digits = m.1, let delimiter = m.2 {
                    // Lists count up from their first number, whatever the later ones say.
                    let number = previousCount.map { $0 + 1 } ?? Int(digits)!
                    count = number
                    let box = m.3.map { "[\($0)] " } ?? ""
                    result.append(.item(marker: "\(number)\(delimiter)", box + resolved(m.4)))
                } else if let box = m.3 {
                    result.append(.task(done: box != " ", line: line.number, resolved(m.4)))
                } else {
                    result.append(.item(marker: "•", resolved(m.4)))
                }
                let inside = children(of: line)
                if !inside.isEmpty {
                    result.append(.nested(blocks(inside, links)))
                    i += inside.count
                }
            } else if isBareMath(trimmed) {
                result.append(.math(trimmed))
            } else if !line.isBlank, i + 1 < lines.count,
                      let m = lines[i + 1].trimmed.wholeMatch(of: #/=+|-{2,}/#) {
                result.append(.heading(m.output.first == "=" ? 1 : 2, resolved(trimmed)))
                i += 1
            } else {
                result += splitImages(resolved(trimmed))
            }
            i += 1
        }
        return result
    }

    /// `[words][label]` and `[label]` become ordinary links once the label is defined somewhere in the note.
    private static func resolveLinks(_ text: String, _ links: [String: String]) -> String {
        guard !links.isEmpty else { return text }
        return text.replacing(#/(`[^`]*`)|\[([^\[\]]+)\](?: ?\[([^\[\]]*)\])?(?!\()/#) { m in
            guard m.1 == nil, let words = m.2 else { return String(m.0) }
            let label = m.3.flatMap { $0.isEmpty ? nil : $0 } ?? words
            return links[label.lowercased()].map { "[\(words)](\($0))" } ?? String(m.0)
        }
    }

    /// Pictures get a row of their own, with any words around them on the rows before and after.
    private static func splitImages(_ line: String) -> [Block] {
        let target = #/!\[([^\]]*)\]\(\s*(<[^>]+>|[^\s)]+)(?:\s+"[^"]*")?\s*\)/#
        let linked = #/\[!\[([^\]]*)\]\(\s*(<[^>]+>|[^\s)]+)(?:\s+"[^"]*")?\s*\)\]\(\s*(<[^>]+>|[^\s)]+)(?:\s+"[^"]*")?\s*\)/#
        func bare(_ url: Substring) -> String { url.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }

        var found: [(Range<String.Index>, Block)] = line.matches(of: linked).map {
            ($0.range, .image(alt: String($0.1), source: bare($0.2), link: bare($0.3)))
        }
        for m in line.matches(of: target) where !found.contains(where: { $0.0.overlaps(m.range) }) {
            found.append((m.range, .image(alt: String(m.1), source: bare(m.2), link: nil)))
        }
        guard !found.isEmpty, !line.contains("`") else { return [.text(line)] }

        var result: [Block] = []
        var rest = line.startIndex
        func addText(upTo end: String.Index) {
            let words = line[rest..<end].trimmingCharacters(in: .whitespaces)
            if !words.isEmpty { result.append(.text(words)) }
        }
        for (range, image) in found.sorted(by: { $0.0.lowerBound < $1.0.lowerBound }) {
            addText(upTo: range.lowerBound)
            result.append(image)
            rest = range.upperBound
        }
        addText(upTo: line.endIndex)
        return result
    }

    /// `$$ … $$` or `\[ … \]`, on one line or several.
    private static func displayMath(_ lines: [Line], _ start: Int) -> (String, Int)? {
        let first = lines[start].trimmed
        for (open, close) in [("$$", "$$"), ("\\[", "\\]")] where first.hasPrefix(open) {
            var body = String(first.dropFirst(open.count))
            var i = start
            while true {
                if let end = body.range(of: close, options: .backwards) {
                    // Words after the equation mean this is a sentence, not a block.
                    guard body[end.upperBound...].allSatisfy(\.isWhitespace) else { return nil }
                    let latex = body[..<end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                    return latex.isEmpty ? nil : (latex, i)
                }
                i += 1
                guard i < lines.count else { return nil }
                body += "\n" + lines[i].text
            }
        }
        return nil
    }

    /// An equation pasted without dollar signs: it has LaTeX in it, no ordinary words, and it parses.
    private static func isBareMath(_ text: String) -> Bool {
        guard looksLikeMath(text), !text.contains("$"), !text.contains("`") else { return false }
        let letters = text
            .replacing(#/\\(?:text|mathrm|operatorname|begin|end)\{[^}]*\}/#, with: " ")
            .replacing(#/\\[A-Za-z]+/#, with: " ")
        // Two letters or more is a word, apart from differentials such as dx.
        let hasWords = letters.split { !$0.isLetter }.contains { $0.count > 2 || ($0.count == 2 && $0.first != "d") }
        return !hasWords && isValid(text)
    }

    private static func looksLikeMath(_ text: String) -> Bool {
        text.contains(#/\\[A-Za-z]+|[A-Za-z0-9)}\]][\^][A-Za-z0-9{\\(+-]|[A-Za-z0-9)}\]]_\{/#)
    }

    private static func isValid(_ latex: String) -> Bool {
        var error: NSError?
        return MTMathListBuilder.build(fromString: latex, error: &error) != nil && error == nil
    }

    /// Ticks or unticks the checkbox on one line, leaving everything else as typed.
    static func toggleTask(_ source: String, line: Int) -> String {
        var lines = source.components(separatedBy: "\n")
        guard lines.indices.contains(line),
              let m = lines[line].firstMatch(of: #/^[\s>]*[-*+]\s+\[([ xX])\]/#) else { return source }
        lines[line].replaceSubrange(m.1.startIndex..<m.1.endIndex, with: m.1 == " " ? "x" : " ")
        return lines.joined(separator: "\n")
    }

    /// The everyday inline tags. Any other HTML is shown as typed.
    private static func htmlToMarkdown(_ text: Substring) -> String {
        guard text.contains("<") else { return String(text) }
        return String(text)
            .replacing(#/<a\s+href="([^"]+)"[^>]*>(.*?)<\/a>/#.ignoresCase()) { "[\($0.2)](<\($0.1)>)" }
            .replacing(#/<\/?(?:strong|b)>/#.ignoresCase(), with: "**")
            .replacing(#/<\/?(?:em|i)>/#.ignoresCase(), with: "*")
            .replacing(#/<\/?(?:del|s)>/#.ignoresCase(), with: "~~")
            .replacing(#/<\/?code>/#.ignoresCase(), with: "`")
            .replacing(#/<br\s*\/?>/#.ignoresCase(), with: "\n")
    }

    /// Swaps inline equations for private-use characters, so Markdown never touches the LaTeX inside.
    /// A dollar sign only opens an equation when it hugs its contents and no digit follows the
    /// closing one, so "$5 and $10" stays money.
    static func pullMath(_ source: String) -> (String, [Character: String]) {
        var found: [Character: String] = [:]
        let pattern = #/(``.+?``|`[^`]*`|\\[$])|\\\((\s*\S.*?)\\\)|\$\$(.+?)\$\$|\$(?![\s$])([^$`]*?[^\s$\\`])\$(?!\d)/#
        func mark(_ latex: Substring) -> String {
            guard found.count < 6000 else { return String(latex) }
            let mark = Character(UnicodeScalar(0xE000 + UInt32(found.count))!)
            found[mark] = String(latex)
            return String(mark)
        }
        // Outside delimiters: a whole column or phrase that is an equation, else single terms like x^{2}.
        func markBare(_ gap: Substring) -> String {
            let plain = htmlToMarkdown(gap)
            guard plain.contains("\\") || plain.contains("^") || plain.contains("_{") else { return plain }
            return plain.replacing(#/[^\s|]+(?:[ ][^\s|]+)*/#) { phrase in
                if isBareMath(String(phrase.output)) { return mark(phrase.output) }
                return String(phrase.output).replacing(#/(?:\{(?:[^{}]|\{[^{}]*\})*\}|[^\s{}])+/#) { term in
                    !term.output.contains("://") && looksLikeMath(String(term.output)) && isValid(String(term.output)) ? mark(term.output) : String(term.output)
                }
            }
        }
        var text = ""
        var rest = source.startIndex
        for m in source.matches(of: pattern) {
            text += markBare(source[rest..<m.range.lowerBound])
            text += (m.2 ?? m.3 ?? m.4).map(mark) ?? String(m.0)  // no capture: inline code, left alone
            rest = m.range.upperBound
        }
        text += markBare(source[rest...])
        while text.hasSuffix("\n") { text.removeLast() }  // a <br> at the end of a line that already ends
        return (text, found)
    }
}

@MainActor
enum MathCache {
    struct Entry {
        let image: NSImage
        let descent: CGFloat
    }
    private static var entries: [String: Entry?] = [:]

    /// Nil when the LaTeX cannot be read; the caller shows the source instead.
    static func equation(_ latex: String, size: CGFloat, block: Bool) -> Entry? {
        let key = "\(size)|\(block)|\(latex)"
        if let known = entries[key] { return known }
        if entries.count > 500 { entries.removeAll() }
        var entry = draw(latex, size: size, block: block)
        // Shrink anything wider than the note.
        if let width = entry?.image.size.width, width > NoteText.lineWidth {
            entry = draw(latex, size: size * NoteText.lineWidth / width * 0.98, block: block)
        }
        entries[key] = .some(entry)
        return entry
    }

    private static func draw(_ latex: String, size: CGFloat, block: Bool) -> Entry? {
        var math = MathImage(
            latex: latex, fontSize: size, textColor: NSColor(white: 0.12, alpha: 1),
            labelMode: block ? .display : .text)
        let (error, image, layout) = math.asImage()
        guard error == nil, let image, let layout, image.size.width > 0 else { return nil }
        return Entry(image: image, descent: layout.descent)
    }
}

enum NoteText {
    static let size: CGFloat = 15
    static let lineWidth: CGFloat = 200
    static let regular = Font.custom("Noteworthy-Light", size: size)

    /// Noteworthy has no italic, so slant it.
    static func font(size: CGFloat, bold: Bool, italic: Bool) -> Font {
        var slant = CGAffineTransform(a: 1, b: 0, c: italic ? 0.22 : 0, d: 1, tx: 0, ty: 0)
        return Font(CTFontCreateWithName((bold ? "Noteworthy-Bold" : "Noteworthy-Light") as CFString, size, &slant))
    }

    @MainActor
    static func inline(_ source: String, size: CGFloat = size, bold: Bool = false) -> Text {
        let (marked, equations) = Markdown.pullMath(source)
        let parsed = (try? AttributedString(
            markdown: marked, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(marked)
        var result = Text("")
        for run in parsed.runs {
            let intent = run.inlinePresentationIntent ?? []
            func styled(_ string: String) -> Text {
                var piece = AttributedString(string)
                piece.font = intent.contains(.code)
                    ? .system(size: size * 0.85, design: .monospaced)
                    : font(size: size, bold: bold || intent.contains(.stronglyEmphasized),
                           italic: intent.contains(.emphasized))
                if intent.contains(.code) { piece.backgroundColor = .black.opacity(0.08) }
                if intent.contains(.strikethrough) { piece.strikethroughStyle = .single }
                if let link = run.link {
                    piece.link = link
                    piece.underlineStyle = .single
                }
                return Text(piece)
            }
            var plain = ""
            for character in parsed[run.range].characters {
                guard let latex = equations[character] else {
                    plain.append(character)
                    continue
                }
                result = result + styled(plain)
                plain = ""
                if let math = MathCache.equation(latex, size: size, block: false) {
                    result = result + Text(Image(nsImage: math.image)).baselineOffset(-math.descent)
                } else {
                    result = result + styled("$\(latex)$").foregroundColor(.red)
                }
            }
            result = result + styled(plain)
        }
        return result
    }
}

/// Pictures from the web or from a file on this Mac, loaded once each.
@MainActor @Observable
final class ImageStore {
    static let shared = ImageStore()
    private var images: [String: NSImage] = [:]
    @ObservationIgnored private var requested: Set<String> = []

    func image(_ source: String) -> NSImage? { images[source] }

    func load(_ source: String) async {
        guard requested.insert(source).inserted else { return }
        if source.hasPrefix("https://"), let url = URL(string: source) {
            guard let (data, _) = try? await URLSession.shared.data(from: url) else {
                requested.remove(source)  // offline: try again next time the note opens
                return
            }
            images[source] = NSImage(data: data)
        } else {
            let path = source.hasPrefix("file://") ? URL(string: source)?.path ?? source : source
            images[source] = NSImage(contentsOfFile: NSString(string: path).expandingTildeInPath)
        }
    }
}

private struct NoteImage: View {
    let alt: String
    let source: String

    var body: some View {
        Group {
            if let image = ImageStore.shared.image(source) {
                let scale = min(1, NoteText.lineWidth / image.size.width, 200 / image.size.height)
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(maxWidth: image.size.width * scale, maxHeight: image.size.height * scale)
                    .accessibilityLabel(alt)
            } else {
                Label(alt.isEmpty ? "Image" : alt, systemImage: "photo").font(NoteText.regular).opacity(0.6)
            }
        }
        .padding(.vertical, 3)
        .task { await ImageStore.shared.load(source) }
    }
}

/// The formatted note. Compared by text only, so the fold animation doesn't format it again on every frame.
struct MarkdownView: View, Equatable {
    let text: String
    let onToggle: (Int) -> Void

    static func == (a: Self, b: Self) -> Bool { a.text == b.text }

    var body: some View {
        BlockList(blocks: Markdown.blocks(text), onToggle: onToggle)
            .tint(Color(red: 0.05, green: 0.25, blue: 0.65))
    }
}

private struct BlockList: View {
    let blocks: [Block]
    let onToggle: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { row($0.element) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func row(_ block: Block) -> some View {
        switch block {
        case .text(let line):
            NoteText.inline(line.isEmpty ? " " : line)
        case .heading(let level, let line):
            NoteText.inline(line, size: [22, 19, 17, 16, 15, 14][level - 1], bold: true)
        case .item(let marker, let line):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(marker).font(NoteText.regular)
                NoteText.inline(line)
            }
        case .task(let done, let line, let label):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Button { onToggle(line) } label: {
                    Image(systemName: done ? "checkmark.square.fill" : "square")
                        .font(.system(size: 13, weight: .medium))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(done ? "Done" : "Not done")
                NoteText.inline(label).strikethrough(done).opacity(done ? 0.55 : 1)
            }
        case .nested(let blocks):
            BlockList(blocks: blocks, onToggle: onToggle).padding(.leading, 14)
        case .quote(let blocks):
            BlockList(blocks: blocks, onToggle: onToggle)
                .opacity(0.8)
                .padding(.leading, 10)
                .overlay(alignment: .leading) { Color.black.opacity(0.3).frame(width: 3) }
        case .rule:
            Color.black.opacity(0.35).frame(height: 1.5).padding(.vertical, 9)
        case .code(let line):
            Text(line.isEmpty ? " " : line)
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .background(.black.opacity(0.08))
        case .math(let latex):
            if let math = MathCache.equation(latex, size: 18, block: true) {
                Image(nsImage: math.image).resizable().scaledToFit()
                    .frame(maxWidth: math.image.size.width, maxHeight: math.image.size.height)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .accessibilityLabel("Equation: \(latex)")
            } else {
                Text(latex).font(.system(size: 12, design: .monospaced)).foregroundStyle(.red)
            }
        case .image(let alt, let source, let link):
            if let link, let url = URL(string: link) {
                Link(destination: url) { NoteImage(alt: alt, source: source) }
            } else {
                NoteImage(alt: alt, source: source)
            }
        }
    }
}
