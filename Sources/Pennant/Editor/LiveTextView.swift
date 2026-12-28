import AppKit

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
        insertionPointColor = Theme.ink
        font = Theme.regular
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
        typingAttributes = [.font: Theme.regular, .foregroundColor: Theme.ink]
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
