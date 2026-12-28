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
    precondition(Markdown.blocks("# Hi #\n\n- a\n  - [x] b\n2. c") == [
        .heading(1, "Hi"), .text(""), .item(marker: "•", "a"),
        .nested([.task(done: true, line: 3, "b")]), .item(marker: "2.", "c"),
    ])
    precondition(Markdown.blocks("A\n===\nB\n---\n\n---\n* * *\n#no") == [
        .heading(1, "A"), .heading(2, "B"), .text(""), .rule, .rule, .text("#no"),
    ])
    precondition(Markdown.blocks("1. a\n\n        <b>\n          x\n\n8. b\n\n    > q\n\n3. c") == [
        .item(marker: "1.", "a"), .nested([.text(""), .code("<b>"), .code("  x")]), .text(""),
        .item(marker: "2.", "b"), .nested([.text(""), .quote([.text("q")])]), .text(""), .item(marker: "3.", "c"),
    ])
    precondition(Markdown.blocks("> #### Q\n>\n>> - [ ] n") == [
        .quote([.heading(4, "Q"), .text(""), .quote([.task(done: false, line: 2, "n")])]),
    ])
    precondition(Markdown.blocks("\tcode\n\n1968\\. A") == [.code("code"), .text(""), .text("1968\\. A")])
    precondition(Markdown.blocks("[a b][1] [1]\n[1]: <https://x.y> \"t\"") == [
        .text("[a b](<https://x.y>) [1](<https://x.y>)"),
    ])
    precondition(Markdown.blocks("see ![t](/a.png \"x\") [![r](/b.jpg)](https://c.d)") == [
        .text("see"), .image(alt: "t", source: "/a.png", link: nil), .image(alt: "r", source: "/b.jpg", link: "https://c.d"),
    ])
    precondition(Markdown.pullMath("<em>a</em> <strong>b</strong><br> `<b>`").0 == "*a* **b**\n `<b>`" && Markdown.pullMath("a<br>").0 == "a")
    precondition(Markdown.pullMath("\\( \\) \\$5").1.isEmpty)
    precondition(Markdown.toggleTask("> - [ ] a", line: 0) == "> - [x] a")
    precondition(Markdown.blocks("```\n# x\n```\n```") == [.code("# x"), .text("```")])
    precondition(Markdown.blocks("$$x$$\n$$\na\nb\n$$\n\\[y\\]\n$$ open") == [
        .math("x"), .math("a\nb"), .math("y"), .text("$$ open"),
    ])
    precondition(Markdown.toggleTask("- [ ] a\n- [x] b [ ]", line: 1) == "- [ ] a\n- [ ] b [ ]")
    precondition(Markdown.toggleTask("- [ ] a", line: 0) == "- [x] a" && Markdown.toggleTask("a", line: 5) == "a")
    precondition(Markdown.pullMath("costs $5 and $10, `$x$`").1.isEmpty)
    precondition(Markdown.pullMath("$a_1*b$ and \\(c\\) = $5").1.values.sorted() == ["a_1*b", "c"])
    // LaTeX pasted without dollar signs.
    func found(_ s: String) -> [String] { Markdown.pullMath(s).1.sorted { $0.key < $1.key }.map(\.value) }
    for line in [#"\int_{0}^{\infty} e^{-x} dx"#, #"\sum_{i=1}^{n} i"#, "x^{2n}", #"\alpha, \beta, \pi"#, "a^2 + b^2 = c^2"] {
        precondition(Markdown.blocks(line) == [.math(line)])
        precondition(found("Some Name    \(line)    \\(\(line)\\)") == [line, line])
    }
    precondition(found(#"so \frac{a + b}{c} is x^2"#) == [#"\frac{a + b}{c}"#, "x^2"])
    for plain in [#"C:\Users\me"#, "snake_case_name ^_^", #"`\frac{a}{b}`"#, "[a](https://x.com/a_b)", "2 * 3 * 4", "- a"] {
        precondition(found(plain).isEmpty)
    }
    precondition(MathCache.equation("\\frac{a}{b}", size: 15, block: false) != nil)
    precondition(MathCache.equation("\\frac{a", size: 15, block: false) == nil)
    print("Self-check passed")
}
#endif
