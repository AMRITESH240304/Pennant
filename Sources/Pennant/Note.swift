import Foundation

enum Edge: String, Codable { case left, right, top }

enum EdgeMode: String, CaseIterable {
    case left, right, both, top

    static let key = "edgeMode"
    static var current: EdgeMode {
        EdgeMode(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .left
    }

    var title: String {
        switch self {
        case .left: "Left Edge"
        case .right: "Right Edge"
        case .both: "Left and Right"
        case .top: "Top Edge"
        }
    }
}

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    var text = ""
    var strokes: [[CGPoint]] = []  // drawing, in points from the top left of the banner body
    var color = 0
    var edge = Edge.left
    var y = 0.0  // place along the edge: 0 = top of the screen, 1 = bottom (left to right on the top edge)
    var displayID: UInt32 = 0
    var isOpen = false

    var isEmpty: Bool { title.isEmpty && text.isEmpty && strokes.isEmpty }

    /// What to call the note where a name is needed, even if the title is blank.
    var displayTitle: String {
        [title, text].lazy.compactMap { $0.split(whereSeparator: \.isNewline).first.map(String.init) }.first
            ?? "New note"
    }
}

extension Note {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        text = try c.decode(String.self, forKey: .text)
        strokes = try c.decodeIfPresent([[CGPoint]].self, forKey: .strokes) ?? []
        color = try c.decode(Int.self, forKey: .color)
        edge = try c.decode(Edge.self, forKey: .edge)
        y = try c.decode(Double.self, forKey: .y)
        displayID = try c.decode(UInt32.self, forKey: .displayID)
        isOpen = try c.decode(Bool.self, forKey: .isOpen)
        if let saved = try c.decodeIfPresent(String.self, forKey: .title) {
            title = saved
        } else {
            // Notes saved before titles existed used their first line as the title.
            let old = text.drop(while: \.isNewline)
            let end = old.firstIndex(where: \.isNewline) ?? old.endIndex
            title = String(old[..<end])
            text = String(old[end...].dropFirst())
        }
    }
}
