import AppKit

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
