import Foundation

enum Edge: String, Codable { case left, right, top }

enum EdgeMode: String, CaseIterable {
    case left, right, both, top

    static var current: EdgeMode {
        EdgeMode(rawValue: UserDefaults.standard.string(forKey: Storage.edgeMode) ?? "") ?? .left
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
