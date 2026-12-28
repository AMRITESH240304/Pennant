import AppKit
import Testing
@testable import Pennant

/// What a note shows: hidden Markdown left out, widgets as ⟨label⟩. `cursor` nil means not typing.
@MainActor
private func shown(_ source: String, _ cursor: Int? = nil) -> String {
    let note = NoteLayout(width: Layout.textSize.width)
    note.storage.setAttributedString(NSAttributedString(string: source))
    note.restyle(cursor: cursor.map { NSRange(location: $0, length: 0) })
    #expect(note.storage.string == source)
    var result = ""
    note.storage.enumerateAttributes(in: NSRange(location: 0, length: note.storage.length)) { attributes, range, _ in
        if let widget = attributes[.widget] as? Widget { result += "⟨\(widget.label)⟩" }
        else if attributes[.hiddenSource] == nil { result += (source as NSString).substring(with: range) }
    }
    return result
}

@MainActor
struct LiveMarkdownTests {
    @Test(arguments: [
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
    ])
    func showsWhatTheMarkdownSays(source: String, expected: String) {
        #expect(shown(source) == expected)
    }

    /// LaTeX pasted without dollar signs.
    @Test(arguments: [#"\int_{0}^{\infty} e^{-x} dx"#, #"\sum_{i=1}^{n} i"#, "x^{2n}", #"\alpha, \beta, \pi"#, "a^2 + b^2 = c^2"])
    func drawsBareEquations(line: String) {
        #expect(shown("a\n" + line) == "a\n⟨\(line)⟩")
        #expect(shown("Some Name    \(line)    \\(\(line)\\)") == "Some Name    ⟨\(line)⟩    ⟨\(line)⟩")
    }

    @Test func opensOnlyThePieceUnderTheCursor() {
        let live = "# T\n**a** and **b** $x$\n- c"
        #expect(shown(live, 0) == "# T\na and b ⟨x⟩\n⟨•⟩c")
        #expect(shown(live, 3) == "T\na and b ⟨x⟩\n⟨•⟩c")
        #expect(shown(live, 6) == "T\n**a** and b ⟨x⟩\n⟨•⟩c")
        #expect(shown(live, 16) == "T\na and **b** ⟨x⟩\n⟨•⟩c")
        #expect(shown(live, 21) == "T\na and b $x$\n⟨•⟩c")
        #expect(shown(live, 24) == "T\na and b ⟨x⟩\n- c" && shown(live, 26) == "T\na and b ⟨x⟩\n⟨•⟩c")
        #expect(shown("$$\nx\n$$\nend", 3) == "$$\nx\n$$\nend")
    }

    @Test func rejectsBrokenLatex() {
        #expect(EquationCache.equation("\\frac{a}{b}", size: 15, block: false) != nil)
        #expect(EquationCache.equation("\\frac{a", size: 15, block: false) == nil)
    }
}
