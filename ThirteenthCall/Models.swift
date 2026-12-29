import Foundation

// MARK: - Story format (Story/story.json)

struct Story: Codable {
    let title: String
    let start: String
    let nodes: [StoryNode]
}

struct StoryNode: Codable, Identifiable {
    let id: String
    var chapter: String?
    var bg: String?
    var chars: [CharSprite]?
    var speaker: String?
    var text: String?
    var effect: String?
    var next: String?
    var choices: [Choice]?
    var nextIf: [NextIf]?
    var ending: Ending?
}

struct CharSprite: Codable {
    let id: String
    var pos: String?
    var variant: String?

    var assetName: String {
        "char_\(id)_\(variant ?? "normal")"
    }
}

struct Choice: Codable {
    let text: String
    let next: String
    var set: [String: FlagValue]?
}

struct NextIf: Codable {
    let flag: String
    var gte: Int?
    var equals: Bool?
    let next: String
}

struct Ending: Codable {
    let id: String
    let title: String
}

/// A flag is either a boolean (set = assign) or an integer counter
/// (set = add to the current value).
enum FlagValue: Codable, Equatable {
    case bool(Bool)
    case int(Int)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else {
            self = .int(try container.decode(Int.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .bool(let value):
            try container.encode(value)
        case .int(let value):
            try container.encode(value)
        }
    }

    var boolValue: Bool {
        switch self {
        case .bool(let value): return value
        case .int(let value): return value != 0
        }
    }

    var intValue: Int {
        switch self {
        case .bool(let value): return value ? 1 : 0
        case .int(let value): return value
        }
    }
}

// MARK: - Saved state

struct BacklogEntry: Codable, Identifiable {
    var id: String = UUID().uuidString
    var speaker: String?
    var text: String
}

struct SaveState: Codable {
    var nodeId: String
    var flags: [String: FlagValue]
    var backlog: [BacklogEntry]
}

struct GameSettings: Codable {
    /// Typewriter speed, characters per second.
    var textSpeed: Double = 45
    /// Seconds to wait in auto mode after a line is fully shown.
    var autoDelay: Double = 2.2
    var vibration: Bool = true
    var muted: Bool = false
}
