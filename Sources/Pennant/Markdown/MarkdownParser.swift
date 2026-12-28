import Foundation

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

/// Reads a note line by line: headings, lists, quotes, code and equations.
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
}
