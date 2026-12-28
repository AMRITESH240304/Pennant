import AppKit
import SwiftMath

@MainActor
enum MathCache {
    struct Entry {
        let image: NSImage
        let descent: CGFloat
    }
    private static var entries: [String: Entry?] = [:]

    /// Nil when the LaTeX cannot be read; the caller shows the source instead.
    static func equation(_ latex: String, size: CGFloat, block: Bool, width limit: CGFloat = 200) -> Entry? {
        let key = "\(size)|\(block)|\(limit)|\(latex)"
        if let known = entries[key] { return known }
        if entries.count > 500 { entries.removeAll() }
        var entry = draw(latex, size: size, block: block)
        // Shrink anything wider than the note.
        if let width = entry?.image.size.width, width > limit {
            entry = draw(latex, size: size * limit / width * 0.98, block: block)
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

/// Pictures from the web or from a file on this Mac, loaded once each.
@MainActor
final class ImageStore {
    static let shared = ImageStore()
    private var images: [String: NSImage] = [:]
    private var requested: Set<String> = []

    static let didLoad = Notification.Name("PennantImageDidLoad")

    /// Nil until it has loaded; `didLoad` is posted then.
    func image(_ source: String) -> NSImage? {
        if images[source] == nil, !requested.contains(source) { Task { await load(source) } }
        return images[source]
    }

    private func load(_ source: String) async {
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
        if images[source] != nil { NotificationCenter.default.post(name: Self.didLoad, object: nil) }
    }
}
