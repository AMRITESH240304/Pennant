import SwiftUI

// Every fixed value in the app: sizes, timings, colours, fonts, and the names data is saved under.

/// Sizes, in points.
enum Layout {
    static let tabHeight: CGFloat = 34
    static let foldedWidth: CGFloat = 8  // ends before a window's red close button
    static let corner: CGFloat = 6
    static let openCorner: CGFloat = 12
    static let openWidth: CGFloat = 230
    static let peekWidth: CGFloat = 150
    static let titleWidth: CGFloat = 118  // leaves room for the buttons, and for the arrow to click and drag
    static let bodyHeight: CGFloat = 270
    static let tip: CGFloat = 44
    static let margin = CGSize(width: 8, height: 10)
    static let textSize = CGSize(width: openWidth - 2 * margin.width, height: bodyHeight - tip - margin.height)
    static let rollRadius: CGFloat = 12  // the cloth while fully rolled up
    static let maxImageHeight: CGFloat = 200
    static let shadow: CGFloat = 14  // room for the shadow on the inner side and below

    // Window sizes. On the top edge the strip lies flat and has a shadow on both sides.
    static func folded(_ edge: Edge) -> CGSize {
        edge == .top ? window(tabHeight, foldedWidth, .top) : window(foldedWidth, tabHeight, edge)
    }
    static func peek(_ edge: Edge) -> CGSize { window(peekWidth, tabHeight, edge) }
    static func open(_ edge: Edge) -> CGSize { window(openWidth, tabHeight + bodyHeight, edge) }

    private static func window(_ width: CGFloat, _ height: CGFloat, _ edge: Edge) -> CGSize {
        CGSize(width: width + shadow * (edge == .top ? 2 : 1), height: height + shadow)
    }
}

/// Timings, in seconds.
enum Motion {
    static let unfold = 0.65
    static let fold = 0.42
    static let slide = 0.25  // the window moving along or to its edge
    static let peek = 0.18
    static let saveDelay = 0.5  // after the last change
}

enum Interaction {
    static let dragThreshold: CGFloat = 4  // less than this is a click
    static let escapeKey: UInt16 = 53
}

/// Where data is kept.
enum Storage {
    static let folder = URL.applicationSupportDirectory.appending(path: "Pennant")
    static let notesFile = "notes.json"
    // UserDefaults keys
    static let edgeMode = "edgeMode"
    static let loginItemOffered = "loginItemOffered"
}

/// Note colours. Notes save a position in this list, so only add to the end.
enum Palette {
    static let colors: [(name: String, color: Color)] = [
        ("Yellow", Color(red: 0.96, green: 0.90, blue: 0.45)),
        ("Coral", Color(red: 1.00, green: 0.56, blue: 0.43)),
        ("Blue", Color(red: 0.70, green: 0.86, blue: 0.95)),
        ("Pink", Color(red: 0.96, green: 0.65, blue: 0.80)),
        ("Green", Color(red: 0.71, green: 0.88, blue: 0.62)),
        ("Purple", Color(red: 0.80, green: 0.73, blue: 0.95)),
        ("Orange", Color(red: 1.00, green: 0.76, blue: 0.42)),
        ("White", Color(red: 0.97, green: 0.96, blue: 0.93)),
    ]

    static func color(_ index: Int) -> Color { colors[min(max(index, 0), colors.count - 1)].color }
}

@MainActor
enum Theme {
    static let textSize: CGFloat = 15
    static let codeSize: CGFloat = 12
    static let equationSize: CGFloat = 18
    static let headingSizes: [CGFloat] = [22, 19, 17, 16, 15, 14]
    static let slant = 0.22  // Noteworthy has no italic

    static let ink = NSColor(white: 0.12, alpha: 1)
    static let dim = NSColor(white: 0.12, alpha: 0.4)
    static let link = NSColor(red: 0.05, green: 0.25, blue: 0.65, alpha: 1)
    static let codeBack = NSColor.black.withAlphaComponent(0.08)

    static let regular = font(textSize, bold: false)
    static let title = Font(font(textSize, bold: true))

    /// The app's own icon. It has a clear border, so it looks about 18 points tall.
    static let menuBarIcon: NSImage = {
        let icon = NSImage(named: NSImage.applicationIconName)?.copy() as? NSImage ?? NSImage()
        icon.size = NSSize(width: 22, height: 22)
        return icon
    }()

    static func font(_ size: CGFloat, bold: Bool) -> NSFont {
        NSFont(name: bold ? "Noteworthy-Bold" : "Noteworthy-Light", size: size) ?? .systemFont(ofSize: size)
    }
}
