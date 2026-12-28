import Foundation
import SwiftMath

/// How one source line is shown. `start` and `end` are UTF-16 offsets in that line.
struct Row: Equatable {
    enum Kind: Equatable {
        case text, code, rule
        case heading(Int)
        case bullet
        case number(String)
        case task(done: Bool)
        case math(String)
        case hidden  // code fences, heading underlines, link definitions
        case mathRest  // later lines of an equation; the first line shows it
    }
    var kind = Kind.text
    var start = 0  // the line's own words start here; anything before is Markdown
    var end: Int?  // set when Markdown follows the words too, as in "# Title #"
    var pad: CGFloat = 0
    var bars: [CGFloat] = []  // where quote bars go
    var group: ClosedRange<Int>  // lines that show their source together
}

/// Something inside a line that is drawn instead of its source.
enum Token: Equatable {
    case math(String)
    case image(alt: String, source: String, link: String?)
}

enum Markdown {
    private struct Line {
        let number: Int
        var text: String
        var start: Int  // where `text` begins in the source line

        var lead: Int { text.prefix { $0 == " " || $0 == "\t" }.count }
        var body: String { String(text.dropFirst(lead)) }
        var trimmed: String { text.trimmingCharacters(in: .whitespaces) }
        var isBlank: Bool { trimmed.isEmpty }
        /// Width of the leading space, with a tab as four.
        var indent: Int { text.prefix(lead).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } }

        func dropping(indent: Int) -> Line {
            var width = 0, count = 0
            for character in text.prefix(lead) where width < indent {
                width += character == "\t" ? 4 : 1
                count += 1
            }
            return dropping(count)
        }
        func dropping(_ count: Int) -> Line {
            Line(number: number, text: String(text.dropFirst(count)), start: start + count)
        }
    }

    /// One row per source line, and the note's link definitions.
    static func rows(_ source: String) -> ([Row], [String: String]) {
        let raw = source.components(separatedBy: "\n")
        var rows = raw.indices.map { Row(group: $0...$0) }
        var links: [String: String] = [:]
        var lines: [Line] = []
        for (number, text) in raw.enumerated() {
            if let m = text.firstMatch(
                of: #/^ {0,3}\[([^\]]+)\]:\s+(<[^>]+>|\S+)(?:\s+(?:"[^"]*"|'[^']*'|\([^)]*\)))?\s*$/#) {
                links[m.1.lowercased()] = m.2.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
                rows[number].kind = .hidden
            } else {
                lines.append(Line(number: number, text: text, start: 0))
            }
        }
        parse(lines, pad: 0, bars: [], into: &rows)
        return (rows, links)
    }

    private static func parse(_ lines: [Line], pad: CGFloat, bars: [CGFloat], into rows: inout [Row]) {
        var count: Int?  // number of the last item, while inside a numbered list
        var i = 0

        func set(_ line: Line, _ kind: Row.Kind, start: Int, end: Int? = nil, group: ClosedRange<Int>? = nil) {
            rows[line.number] = Row(
                kind: kind, start: start, end: end, pad: pad, bars: bars, group: group ?? line.number...line.number)
        }

        /// Everything indented under the list item on line `i`, with that indent removed.
        func children(of item: Line) -> [Line] {
            var end = i + 1
            for k in lines.indices[(i + 1)...] where !lines[k].isBlank {
                guard lines[k].indent >= item.indent + 2 else { break }
                end = k + 1
            }
            let found = lines[(i + 1)..<end]
            guard let first = found.first(where: { !$0.isBlank }) else { return [] }
            return found.map { $0.dropping(indent: item.indent + min(first.indent - item.indent, 4)) }
        }

        while i < lines.count {
            let line = lines[i], body = line.body, trimmed = line.trimmed
            let bodyStart = line.start + line.lead
            let previousCount = count
            if !line.isBlank { count = nil }
            func offset(_ index: String.Index) -> Int { bodyStart + body.utf16.distance(from: body.startIndex, to: index) }

            if let fence = ["```", "~~~"].first(where: trimmed.hasPrefix),
               let end = lines[(i + 1)...].firstIndex(where: { $0.trimmed == fence }) {
                let group = line.number...lines[end].number
                for k in i...end { set(lines[k], k == i || k == end ? .hidden : .code, start: lines[k].start, group: group) }
                i = end
            } else if let (latex, end) = displayMath(lines, i) {
                let group = line.number...lines[end].number
                for k in i...end { set(lines[k], k == i ? .math(latex) : .mathRest, start: lines[k].start, group: group) }
                i = end
            } else if line.indent >= 4, !line.isBlank, i == 0 || lines[i - 1].isBlank {
                var end = i
                for k in lines.indices[i...] where !lines[k].isBlank {
                    guard lines[k].indent >= 4 else { break }
                    end = k
                }
                for k in i...end { set(lines[k], .code, start: lines[k].dropping(indent: 4).start) }
                i = end
            } else if let m = body.firstMatch(of: #/^(#{1,6})\s+(.*?)(?:\s+#+)?\s*$/#) {
                set(line, .heading(m.1.count), start: offset(m.2.startIndex), end: offset(m.2.endIndex))
            } else if trimmed.contains(#/^(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$/#) {
                set(line, .rule, start: bodyStart)
            } else if trimmed.hasPrefix(">") {
                let end = lines[i...].firstIndex { !$0.trimmed.hasPrefix(">") } ?? lines.count
                parse(lines[i..<end].map {
                    let inside = $0.dropping($0.lead + 1)
                    return inside.text.hasPrefix(" ") ? inside.dropping(1) : inside
                }, pad: pad + 12, bars: bars + [pad], into: &rows)
                i = end - 1
            } else if let m = body.firstMatch(of: #/^(?:[-*+]|(\d{1,9})([.)]))\s+(?:\[([ xX])\]\s+)?(.*)$/#) {
                let words = offset(m.4.startIndex)
                if let digits = m.1, let delimiter = m.2 {
                    // Lists count up from their first number, whatever the later ones say.
                    let number = previousCount.map { $0 + 1 } ?? Int(digits)!
                    count = number
                    set(line, .number("\(number)\(delimiter)"), start: m.3.map { offset($0.startIndex) - 1 } ?? words)
                } else if let box = m.3 {
                    set(line, .task(done: box != " "), start: words)
                } else {
                    set(line, .bullet, start: words)
                }
                let inside = children(of: line)
                parse(inside, pad: pad + 14, bars: bars, into: &rows)
                i += inside.count
            } else if isBareMath(trimmed) {
                set(line, .math(trimmed), start: line.start)
            } else if !line.isBlank, i + 1 < lines.count,
                      let m = lines[i + 1].trimmed.wholeMatch(of: #/=+|-{2,}/#) {
                set(line, .heading(m.output.first == "=" ? 1 : 2), start: bodyStart)
                set(lines[i + 1], .hidden, start: lines[i + 1].start, group: line.number...lines[i + 1].number)
                i += 1
            } else {
                set(line, .text, start: line.start)
            }
            i += 1
        }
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
        guard looksLikeMath(text), !text.contains("</"), !text.contains("$"), !text.contains("`") else { return false }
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

    // MARK: Inside a line

    /// Finds the equations and pictures in a line.
    /// A dollar sign only opens an equation when it hugs its contents and no digit follows the
    /// closing one, so "$5 and $10" stays money.
    static func tokens(_ source: String, _ links: [String: String] = [:]) -> [(range: Range<String.Index>, token: Token)] {
        let code = #/``.+?``|`[^`]*`|\\\$/#
        let picture = #/(\[)?!\[([^\]]*)\](?:\(\s*(<[^>]+>|[^\s)]+)(?:\s+"[^"]*")?\s*\)|\[([^\]]+)\])(?:\]\(\s*(<[^>]+>|[^\s)]+)(?:\s+"[^"]*")?\s*\))?/#
        let math = #/\\\((\s*\S.*?)\\\)|\$\$(.+?)\$\$|\$(?![\s$])([^$`]*?[^\s$\\`])\$(?!\d)/#
        func bare(_ url: Substring) -> String { url.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }

        var taken = source.matches(of: code).map(\.range)
        var found: [(range: Range<String.Index>, token: Token)] = []
        func add(_ range: Range<String.Index>, _ token: Token) {
            guard !taken.contains(where: { $0.overlaps(range) }) else { return }
            taken.append(range)
            found.append((range, token))
        }
        for m in source.matches(of: picture) {
            guard let address = m.3.map(bare) ?? m.4.flatMap({ links[$0.lowercased()] }) else { continue }
            let isLinked = m.1 != nil && m.5 != nil
            let start = m.1 != nil && !isLinked ? source.index(after: m.range.lowerBound) : m.range.lowerBound
            add(start..<m.range.upperBound, .image(alt: String(m.2), source: address, link: isLinked ? m.5.map(bare) : nil))
        }
        for m in source.matches(of: math) { add(m.range, .math(String(m.1 ?? m.2 ?? m.3 ?? ""))) }

        // LaTeX without dollar signs: a whole column or phrase that is an equation, else single terms like x^{2}.
        if source.contains("\\") || source.contains("^") || source.contains("_{") {
            var gaps: [Range<String.Index>] = []
            var rest = source.startIndex
            for range in taken.sorted(by: { $0.lowerBound < $1.lowerBound }) where range.lowerBound >= rest {
                gaps.append(rest..<range.lowerBound)
                rest = range.upperBound
            }
            gaps.append(rest..<source.endIndex)
            for phrase in gaps.flatMap({ source[$0].matches(of: #/[^\s|]+(?:[ ][^\s|]+)*/#) }) {
                if isBareMath(String(phrase.output)) {
                    add(phrase.range, .math(String(phrase.output)))
                } else {
                    for term in phrase.output.matches(of: #/(?:\{(?:[^{}]|\{[^{}]*\})*\}|[^\s{}<>])+/#)
                    where !term.output.contains("://") && looksLikeMath(String(term.output)) && isValid(String(term.output)) {
                        add(term.range, .math(String(term.output)))
                    }
                }
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    struct Span {
        enum Look { case plain, marker, styled }
        var look = Look.marker
        var intent: InlinePresentationIntent = []
        var link: URL?
        var token: Token?  // on the first character of a token
        var isInToken = false
    }

    /// What each character of a line is: words, styled words, or Markdown to hide. Apple's parser
    /// decides what the line says; matching its words back to the source shows which characters
    /// were Markdown. Nil if they can't be matched, so the source is shown.
    static func spans(_ source: String, _ links: [String: String]) -> [Span]? {
        let characters = Array(source)
        var spans = Array(repeating: Span(), count: characters.count)
        let found = tokens(source, links)
        guard found.count < 6000 else { return nil }

        // Stand-ins keep Markdown away from the LaTeX and addresses inside tokens.
        var marked = "", rest = source.startIndex
        var places: [Character: (Range<Int>, Token)] = [:]
        for (n, item) in found.enumerated() {
            let mark = Character(UnicodeScalar(0xE000 + UInt32(n))!)
            marked += source[rest..<item.range.lowerBound] + String(mark)
            let start = source.distance(from: source.startIndex, to: item.range.lowerBound)
            places[mark] = (start..<start + source.distance(from: item.range.lowerBound, to: item.range.upperBound), item.token)
            rest = item.range.upperBound
        }
        marked = resolveLinks(htmlToMarkdown(marked + source[rest...]), links)
        guard let parsed = try? AttributedString(
            markdown: marked, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else { return nil }

        var at = 0
        var openLink: URL?
        for run in parsed.runs {
            if openLink != nil, run.link != openLink { at = skipAddress(characters, at) }
            openLink = run.link
            let intent = run.inlinePresentationIntent ?? []
            for character in parsed[run.range].characters {
                if let (range, token) = places[character] {
                    for k in range { spans[k] = Span(look: .styled, intent: intent, link: run.link, isInToken: true) }
                    spans[range.lowerBound].token = token
                    at = range.upperBound
                } else if character != "\n" {  // a <br>
                    while at < characters.count, characters[at] != character { at += 1 }
                    guard at < characters.count else { return nil }
                    spans[at] = Span(look: intent.isEmpty && run.link == nil ? .plain : .styled, intent: intent, link: run.link)
                    at += 1
                }
            }
        }
        return spans
    }

    /// Steps over the `](address "title")` or `][label]` after a link's words.
    private static func skipAddress(_ text: [Character], _ start: Int) -> Int {
        var at = start
        while at < text.count, "*_~`".contains(text[at]) { at += 1 }
        guard at + 1 < text.count, text[at] == "]", text[at + 1] == "(" || text[at + 1] == "[" else { return start }
        let open = text[at + 1], close: Character = open == "(" ? ")" : "]"
        var depth = 0, inTitle = false
        for k in (at + 1)..<text.count {
            if text[k] == "\"" { inTitle.toggle() }
            if inTitle { continue }
            if text[k] == open { depth += 1 }
            if text[k] == close { depth -= 1 }
            if depth == 0 { return k + 1 }
        }
        return start
    }

    /// `[words][label]` and `[label]` become ordinary links once the label is defined somewhere in the note.
    private static func resolveLinks(_ text: String, _ links: [String: String]) -> String {
        guard !links.isEmpty else { return text }
        return text.replacing(#/(`[^`]*`)|\[([^\[\]]+)\](?: ?\[([^\[\]]*)\])?(?!\()/#) { m in
            guard m.1 == nil, let words = m.2 else { return String(m.0) }
            let label = m.3.flatMap { $0.isEmpty ? nil : $0 } ?? words
            return links[label.lowercased()].map { "[\(words)](<\($0)>)" } ?? String(m.0)
        }
    }

    /// The everyday inline tags, outside code. Any other HTML is shown as typed.
    private static func htmlToMarkdown(_ text: String) -> String {
        guard text.contains("<") else { return text }
        func convert(_ part: Substring) -> String {
            String(part)
                .replacing(#/<a\s+href="([^"]+)"[^>]*>(.*?)<\/a>/#.ignoresCase()) { "[\($0.2)](<\($0.1)>)" }
                .replacing(#/<\/?(?:strong|b)>/#.ignoresCase(), with: "**")
                .replacing(#/<\/?(?:em|i)>/#.ignoresCase(), with: "*")
                .replacing(#/<\/?(?:del|s)>/#.ignoresCase(), with: "~~")
                .replacing(#/<\/?code>/#.ignoresCase(), with: "`")
                .replacing(#/<br\s*\/?>/#.ignoresCase(), with: "\n")
        }
        var result = "", rest = text.startIndex
        for m in text.matches(of: #/``.+?``|`[^`]*`/#) {
            result += convert(text[rest..<m.range.lowerBound]) + m.output
            rest = m.range.upperBound
        }
        return result + convert(text[rest...])
    }
}
