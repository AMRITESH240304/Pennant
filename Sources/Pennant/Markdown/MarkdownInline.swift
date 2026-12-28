import Foundation
import SwiftMath

/// Something inside a line that is drawn instead of its source.
enum Token: Equatable {
    case math(String)
    case image(alt: String, source: String, link: String?)
}

/// Reads what is inside one line: bold, links, equations and pictures.
extension Markdown {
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

    /// An equation pasted without dollar signs: it has LaTeX in it, no ordinary words, and it parses.
    static func isBareMath(_ text: String) -> Bool {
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
}
