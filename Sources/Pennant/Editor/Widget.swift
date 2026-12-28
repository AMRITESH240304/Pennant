import AppKit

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
        let string = NSAttributedString(string: text, attributes: [.font: Theme.regular, .foregroundColor: Theme.ink])
        let ascent = Theme.regular.ascender
        return Widget(text, size: CGSize(width: ceil(string.size().width) + trailing, height: 0)) { at in
            string.draw(at: CGPoint(x: at.x, y: at.y - ascent))
        }
    }

    @MainActor static func symbol(_ name: String, _ label: String, isCheckbox: Bool = false) -> Widget {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium)
                .applying(.init(paletteColors: name.hasSuffix(".fill") ? [Theme.inkContrast, Theme.ink] : [Theme.ink]))) ?? NSImage()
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
