import Foundation

struct AdventureStore {
    static func loadBundled(named name: String = "adventure") throws -> Adventure {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: name, withExtension: "json") {
            return try load(from: url)
        }
        #endif

        if let url = Bundle.main.url(forResource: name, withExtension: "json") {
            return try load(from: url)
        }

        throw NSError(domain: "StoryEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not find resource \(name).json in app bundle"])
    }

    static func load(from url: URL) throws -> Adventure {
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(Adventure.self, from: data)
    }

    static func save(_ adventure: Adventure, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(adventure)
        try data.write(to: url, options: .atomic)
    }

    static func exportPackage(_ adventure: Adventure, to directoryURL: URL) throws -> URL {
        let safeID = sanitizeFileName(adventure.id.isEmpty ? "adventure" : adventure.id)
        let packageURL = directoryURL.appendingPathComponent("\(safeID)-package", isDirectory: true)
        try FileManager.default.createDirectory(at: packageURL, withIntermediateDirectories: true)

        let adventureURL = packageURL.appendingPathComponent("adventure.json")
        try save(adventure, to: adventureURL)

        let manifest = ExportManifest(
            id: adventure.id,
            title: adventure.title,
            startSceneID: adventure.startSceneID,
            sceneCount: adventure.scenes.count,
            exportedAt: ISO8601DateFormatter().string(from: Date())
        )
        let manifestData = try JSONEncoder.pretty.encode(manifest)
        try manifestData.write(to: packageURL.appendingPathComponent("manifest.json"), options: .atomic)

        let readme = """
        # Adventure Package

        This package was exported from StoryEngine Studio.

        Files:
        - `adventure.json`: the adventure content
        - `manifest.json`: export metadata

        To use:
        1. Open StoryEngine Studio.
        2. Click Open.
        3. Select `adventure.json`.
        """
        guard let readmeData = readme.data(using: .utf8) else {
            throw NSError(domain: "StoryEngine", code: 3, userInfo: [NSLocalizedDescriptionKey: "Could not encode export README"])
        }
        try readmeData.write(to: packageURL.appendingPathComponent("README.md"), options: .atomic)

        return packageURL
    }

    static func starterAdventure() -> Adventure {
        Adventure(
            id: "new-adventure",
            title: "New Adventure",
            startSceneID: "start",
            initialState: InitialState(
                stats: ["strength": 1, "wits": 1, "gold": 0],
                inventory: [],
                flags: [:]
            ),
            scenes: [
                Scene(
                    id: "start",
                    title: "Start",
                    text: "This is your opening scene.",
                    choices: [
                        Choice(id: "end", text: "End Adventure", toSceneID: "ending", condition: nil, effects: [])
                    ]
                ),
                Scene(id: "ending", title: "Ending", text: "Build your world from here.", choices: [])
            ]
        )
    }

    static func initialGameState(for adventure: Adventure) -> GameState {
        GameState(
            currentSceneID: adventure.startSceneID,
            stats: adventure.initialState.stats,
            inventory: Set(adventure.initialState.inventory),
            flags: adventure.initialState.flags,
            history: []
        )
    }

    private static func sanitizeFileName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let scalars = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let sanitized = String(scalars)
            .replacingOccurrences(of: "--", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return sanitized.isEmpty ? "adventure" : sanitized
    }
}

struct SaveSystem {
    static func save(_ state: GameState, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    static func load(from path: String) throws -> GameState {
        let url = URL(fileURLWithPath: path)
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(GameState.self, from: data)
    }
}

private struct ExportManifest: Codable {
    let id: String
    let title: String
    let startSceneID: String
    let sceneCount: Int
    let exportedAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case startSceneID = "startSceneId"
        case sceneCount
        case exportedAt
    }
}

private extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
