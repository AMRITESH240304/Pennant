import AppKit
import Testing
@testable import Pennant

@MainActor
final class HouseStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    deinit { try? FileManager.default.removeItem(at: folder) }

    @Test func readsClothColourAndSkipsMissingPictures() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, cloth) in [("night-watch", NSColor.black), ("sun", .yellow)] {
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 56, pixelsHigh: 99, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            cloth.setFill()
            NSRect(x: 0, y: 0, width: 56, height: 99).fill()
            NSColor.red.setFill()  // the emblem
            NSRect(x: 15, y: 30, width: 25, height: 40).fill()
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: name + ".png"))
        }
        let store = HouseStore(folders: [folder])
        #expect(store.names == ["night-watch", "sun"] && HouseStore.title("night-watch") == "Night Watch")
        #expect(store.house("night-watch")?.isDark == true && store.house("sun")?.isDark == false)
        #expect(store.emblem("sun") != nil && store.house("gone") == nil && store.house("../sun") == nil)
    }

    @Test func worksWithoutTheFolder() {
        #expect(HouseStore(folders: [folder]).names.isEmpty)
    }

    @Test func everyShippedBannerLoads() {
        let shipped = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Houses").standardizedFileURL
        let store = HouseStore(folders: [folder, shipped])
        #expect(store.names.count == 15)
        for name in store.names { #expect(store.house(name) != nil && store.emblem(name) != nil, "\(name)") }
        // The cloth is measured, not the emblem.
        for name in ["stark", "lannister", "targaryen", "greyjoy"] { #expect(store.house(name)?.isDark == true, "\(name)") }
        for name in ["baratheon", "clegane", "mormont"] { #expect(store.house(name)?.isDark == false, "\(name)") }
    }
}
