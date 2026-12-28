import AppKit

/// A banner picture used as a note's background.
struct House {
    let image: NSImage  // faded, so writing stays readable over the emblem
    let color: NSColor  // the cloth
    let isDark: Bool  // needs light writing
}

/// Banner pictures, named after their files. Some come with the app; people can add their own
/// to the Houses folder next to the notes.
@MainActor
final class HouseStore {
    static let shared = HouseStore(folders: [
        Bundle.main.resourceURL?.appending(path: Storage.housesFolder), Storage.folder.appending(path: Storage.housesFolder),
    ].compactMap { $0 })

    let names: [String]
    private let files: [String: URL]
    private var houses: [String: House] = [:]
    private var emblems: [String: NSImage] = [:]

    /// A picture in a later folder replaces one of the same name.
    init(folders: [URL]) {
        var files: [String: URL] = [:]
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            where file.pathExtension.lowercased() == "png" {
                files[file.deletingPathExtension().lastPathComponent] = file
            }
        }
        self.files = files
        names = files.keys.sorted()
    }

    static func title(_ name: String) -> String { name.replacing("-", with: " ").capitalized }

    /// Nil when the picture is missing, so the note falls back to its plain colour.
    func house(_ name: String) -> House? {
        if let known = houses[name] { return known }
        guard let picture = picture(name), let color = Self.clothColor(picture) else { return nil }
        let size = CGSize(width: Layout.openWidth, height: Layout.tabHeight + Layout.houseBodyHeight)
        let scale = 2.0
        guard let context = Self.bitmap(Int(size.width * scale), Int(size.height * scale)) else { return nil }
        let area = CGRect(x: 0, y: 0, width: context.width, height: context.height)
        context.interpolationQuality = .high
        context.draw(picture, in: area)
        context.setBlendMode(.sourceAtop)
        context.setFillColor(color.withAlphaComponent(Theme.houseFade).cgColor)
        context.fill(area)
        guard let faded = context.makeImage() else { return nil }
        let house = House(image: NSImage(cgImage: faded, size: size), color: color, isDark: Self.brightness(color) < 0.18)
        houses[name] = house
        return house
    }

    /// The middle of the banner, for the picker.
    func emblem(_ name: String) -> NSImage? {
        if let known = emblems[name] { return known }
        guard let picture = picture(name) else { return nil }
        let side = picture.width
        guard let crop = picture.cropping(to: CGRect(x: 0, y: picture.height / 7, width: side, height: side)),
              let context = Self.bitmap(96, 96) else { return nil }
        context.interpolationQuality = .high
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 96, height: 96))
        emblems[name] = context.makeImage().map { NSImage(cgImage: $0, size: CGSize(width: 32, height: 32)) }
        return emblems[name]
    }

    private func picture(_ name: String) -> CGImage? {
        guard let file = files[name], let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func bitmap(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// The middle value of each channel, which the emblem hardly shifts.
    private static func clothColor(_ picture: CGImage) -> NSColor? {
        guard let context = bitmap(64, 112) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 64, height: 112))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let solid = stride(from: 0, to: 64 * 112 * 4, by: 4).filter { data[$0 + 3] > 230 }
        guard !solid.isEmpty else { return nil }
        let middle = (0..<3).map { channel in CGFloat(solid.map { data[$0 + channel] }.sorted()[solid.count / 2]) / 255 }
        return NSColor(srgbRed: middle[0], green: middle[1], blue: middle[2], alpha: 1)
    }

    /// Relative luminance as in WCAG; below 0.18 white reads better than black.
    private static func brightness(_ color: NSColor) -> CGFloat {
        func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }
}
