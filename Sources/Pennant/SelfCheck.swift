#if DEBUG
import Foundation

/// Run with: .build/debug/Pennant --check
@MainActor
func selfCheck() {
    let screen = CGRect(x: 100, y: 50, width: 1000, height: 800)
    precondition(EdgeSnapper.edge(mode: .left, centerX: 1000, screen: screen) == .left)
    precondition(EdgeSnapper.edge(mode: .right, centerX: 110, screen: screen) == .right)
    precondition(EdgeSnapper.edge(mode: .both, centerX: 590, screen: screen) == .left)
    precondition(EdgeSnapper.edge(mode: .both, centerX: 610, screen: screen) == .right)

    precondition(EdgeSnapper.edge(mode: .top, centerX: 110, screen: screen) == .top)

    for edge in [Edge.left, .right, .top] {
        for y in [0, 0.3, 1] {
            let frames = [Layout.folded(edge), Layout.peek(edge), Layout.open(edge)].map {
                EdgeSnapper.frame(edge: edge, y: y, size: $0, screen: screen)
            }
            precondition(frames.allSatisfy(screen.contains))
            precondition(abs(EdgeSnapper.fraction(edge: edge, frame: frames[0], screen: screen) - y) < 0.0001)
            if edge == .top { precondition(frames.allSatisfy { $0.maxY == 850 } && frames[0].midX == frames[1].midX) }
            if edge == .left { precondition(frames.allSatisfy { $0.minX == 100 }) }
            if edge == .right { precondition(frames.allSatisfy { $0.maxX == 1100 }) }
        }
        let outside = CGRect(x: 5000, y: -5000, width: 20, height: 20)
        precondition(EdgeSnapper.fraction(edge: edge, frame: outside, screen: screen) == 1)
    }

    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = NoteStore(folder: folder)
    let note = Note(title: "Sprint 3", text: "one\ntwo", strokes: [[CGPoint(x: 1, y: 2.5)]], color: 2, edge: .right, y: 0.4, displayID: 7, isOpen: true)
    precondition(note.displayTitle == "Sprint 3" && Note(text: "\nbody").displayTitle == "body")
    precondition(Note().displayTitle == "New note")
    // Notes from before titles existed: first line becomes the title, nothing else changes.
    for (old, title, text) in [("Code\n- a\n\n- b", "Code", "- a\n\n- b"), ("One line", "One line", ""), ("", "", "")] {
        var json = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(Note(text: old))) as! [String: Any]
        json["title"] = nil
        json["strokes"] = nil
        let note = try! JSONDecoder().decode(Note.self, from: JSONSerialization.data(withJSONObject: json))
        precondition(note.title == title && note.text == text)
    }
    store.add(note)
    store.saveNow()
    precondition(NoteStore(folder: folder).notes == [note])

    try! Data("not json".utf8).write(to: folder.appending(path: "notes.json"))
    let broken = NoteStore(folder: folder)
    precondition(broken.notes.isEmpty && broken.problem != nil)
    let files = try! FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(files.count == 1 && files[0].hasPrefix("notes.bad-"))
    // What a note shows: hidden Markdown left out, widgets as ⟨label⟩. `cursor` nil means not typing.
    func shown(_ source: String, _ cursor: Int? = nil) -> String {
        let note = NoteLayout(width: Layout.textSize.width)
        note.storage.setAttributedString(NSAttributedString(string: source))
        note.restyle(cursor: cursor.map { NSRange(location: $0, length: 0) })
        precondition(note.storage.string == source)
        var result = ""
        note.storage.enumerateAttributes(in: NSRange(location: 0, length: note.storage.length)) { attributes, range, _ in
            if let widget = attributes[.widget] as? Widget { result += "⟨\(widget.label)⟩" }
            else if attributes[.hiddenSource] == nil { result += (source as NSString).substring(with: range) }
        }
        return result
    }
    for (source, expected) in [
        ("# Hi #\n\n- a\n  - [x] b\n2. c", "Hi\n\n⟨•⟩a\n⟨[x]⟩b\n⟨2.⟩c"),
        ("A\n===\nB\n---\n\n#no", "A\n\nB\n\n\n#no"),
        ("1. a\n\n        <b>\n          x\n\n8. b\n\n    > q\n\n3. c", "⟨1.⟩a\n\n<b>\n  x\n\n⟨2.⟩b\n\nq\n\n⟨3.⟩c"),
        ("> #### Q\n>\n>> - [ ] n", "Q\n\n⟨[ ]⟩n"),
        ("```\n# x\n```\n```", "\n# x\n\n```"),
        ("\tcode\n\n1968\\. A", "code\n\n1968. A"),
        ("**b** __b__ a**b**c *i* a*i*c ***x*** `c` ``a `b` c`` ~~s~~", "b b abc i aic x c a `b` c s"),
        ("[Duck](https://d.co \"The best of\") the best", "Duck the best"),
        ("<https://x.y> <a@b.co> the **[EFF](https://eff.org)**.", "https://x.y a@b.co the EFF."),
        ("a [b c][1] [1]\n[1]: <https://x.y> \"t\"", "a b c 1\n"),
        ("[n](https://e.org/W_%28n%29) and [n](https://e.org/W_(n)) x", "n and n x"),
        ("see ![t](/a.png \"x\") [![r](/b.jpg)](https://c.d)", "see ⟨▧ t⟩ ⟨▧ r⟩"),
        ("\\* \\_ \\( \\) \\$5", "* _ ( ) $5"),
        ("<em>a</em> <strong>b</strong> `<b>` <a href=\"https://x.y/a b\">l</a> <div>", "a b <b> l <div>"),
        ("costs $5 and $10, `$x$`", "costs $5 and $10, $x$"),
        ("$a_1*b$ and \\(c\\) = $5", "⟨a_1*b⟩ and ⟨c⟩ = $5"),
        ("$$x$$\n$$\na\nb\n$$\n\\[y\\]\n$$ open", "⟨x⟩\n⟨a\nb⟩\n\n\n\n⟨y⟩\n$$ open"),
        ("so \\frac{a + b}{c} is x^2", "so ⟨\\frac{a + b}{c}⟩ is ⟨x^2⟩"),
        ("$\\frac{a$", "$\\frac{a$"),
        ("C:\\Users\\me snake_case_name ^_^ 2 * 3 * 4", "C:\\Users\\me snake_case_name ^_^ 2 * 3 * 4"),
        ("👩‍👩‍👧 **é** $x$ 🇮🇳", "👩‍👩‍👧 é ⟨x⟩ 🇮🇳"),
    ] {
        precondition(shown(source) == expected, "\(source) showed \(shown(source))")
    }
    for line in [#"\int_{0}^{\infty} e^{-x} dx"#, #"\sum_{i=1}^{n} i"#, "x^{2n}", #"\alpha, \beta, \pi"#, "a^2 + b^2 = c^2"] {
        precondition(shown("a\n" + line) == "a\n⟨\(line)⟩")
        precondition(shown("Some Name    \(line)    \\(\(line)\\)") == "Some Name    ⟨\(line)⟩    ⟨\(line)⟩")
    }
    // Only the piece under the cursor shows its source.
    let live = "# T\n**a** and **b** $x$\n- c"
    precondition(shown(live, 0) == "# T\na and b ⟨x⟩\n⟨•⟩c")
    precondition(shown(live, 3) == "T\na and b ⟨x⟩\n⟨•⟩c")
    precondition(shown(live, 6) == "T\n**a** and b ⟨x⟩\n⟨•⟩c")
    precondition(shown(live, 16) == "T\na and **b** ⟨x⟩\n⟨•⟩c")
    precondition(shown(live, 21) == "T\na and b $x$\n⟨•⟩c")
    precondition(shown(live, 24) == "T\na and b ⟨x⟩\n- c" && shown(live, 26) == "T\na and b ⟨x⟩\n⟨•⟩c")
    precondition(shown("$$\nx\n$$\nend", 3) == "$$\nx\n$$\nend")
    precondition(MathCache.equation("\\frac{a}{b}", size: 15, block: false) != nil)
    precondition(MathCache.equation("\\frac{a", size: 15, block: false) == nil)
    print("Self-check passed")
}
#endif
