import Foundation

struct Adventure: Codable, Equatable {
    var id: String
    var title: String
    var startSceneID: String
    var initialState: InitialState
    var scenes: [Scene]

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case startSceneID = "startSceneId"
        case initialState
        case scenes
    }
}

struct InitialState: Codable, Equatable {
    var stats: [String: Int]
    var inventory: [String]
    var flags: [String: Bool]
}

struct Scene: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var text: String
    var textBlocks: [TextBlock]
    var choices: [Choice]

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case text
        case textBlocks
        case choices
    }

    init(id: String, title: String, text: String, textBlocks: [TextBlock]? = nil, choices: [Choice]) {
        self.id = id
        self.title = title
        self.text = text
        self.textBlocks = textBlocks ?? []
        self.choices = choices
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        text = try container.decode(String.self, forKey: .text)
        textBlocks = try container.decodeIfPresent([TextBlock].self, forKey: .textBlocks) ?? []
        choices = try container.decode([Choice].self, forKey: .choices)
    }
}

struct TextBlock: Codable, Identifiable, Equatable {
    var id: String
    var condition: String?
    var text: String

    enum CodingKeys: String, CodingKey {
        case id
        case condition
        case text
    }

    init(id: String = UUID().uuidString, condition: String? = nil, text: String) {
        self.id = id
        self.condition = condition
        self.text = text
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        condition = try container.decodeIfPresent(String.self, forKey: .condition)
        text = try container.decode(String.self, forKey: .text)
    }
}

struct Choice: Codable, Identifiable, Equatable {
    var id: String
    var text: String
    var toSceneID: String
    var condition: String?
    var effects: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case text
        case toSceneID = "toSceneId"
        case condition
        case effects
    }
}

struct GameState: Codable, Equatable {
    var currentSceneID: String
    var stats: [String: Int]
    var inventory: Set<String>
    var flags: [String: Bool]
    var history: [String]
}
