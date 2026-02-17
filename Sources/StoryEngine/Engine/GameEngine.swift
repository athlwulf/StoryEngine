import Foundation

struct DisplayChoice {
    let choice: Choice
    let enabled: Bool
    let disabledReason: String?
}

final class GameEngine {
    private let adventure: Adventure
    private(set) var state: GameState

    init(adventure: Adventure, state: GameState) {
        self.adventure = adventure
        self.state = state
    }

    func currentScene() -> Scene? {
        adventure.scenes.first { $0.id == state.currentSceneID }
    }

    func visibleChoices(for scene: Scene) -> [DisplayChoice] {
        scene.choices.map { choice in
            guard let condition = choice.condition else {
                return DisplayChoice(choice: choice, enabled: true, disabledReason: nil)
            }

            do {
                let passed = try ConditionEvaluator.evaluate(condition, state: state)
                if passed {
                    return DisplayChoice(choice: choice, enabled: true, disabledReason: nil)
                }
                return DisplayChoice(choice: choice, enabled: false, disabledReason: "Condition not met: \(condition)")
            } catch {
                return DisplayChoice(choice: choice, enabled: false, disabledReason: "Invalid condition: \(error)")
            }
        }
    }

    func renderedSceneText(_ scene: Scene) -> String {
        var lines: [String] = [Renderer.render(scene.text, state: state)]

        for block in scene.textBlocks {
            guard let condition = block.condition else {
                lines.append(Renderer.render(block.text, state: state))
                continue
            }

            if (try? ConditionEvaluator.evaluate(condition, state: state)) == true {
                lines.append(Renderer.render(block.text, state: state))
            }
        }

        return lines.joined(separator: "\n")
    }

    func apply(choice: Choice) throws {
        try EffectEngine.apply(choice.effects, to: &state)
        state.history.append(choice.id)
        state.currentSceneID = choice.toSceneID
    }
}

enum CLI {
    static func run(adventure: Adventure) {
        var engine = GameEngine(adventure: adventure, state: AdventureStore.initialGameState(for: adventure))
        let savePath = FileManager.default.currentDirectoryPath + "/savegame.json"

        print("\n=== \(adventure.title) ===")
        print("Type a choice number, or commands: :save, :load, :state, :quit\n")

        while true {
            guard let scene = engine.currentScene() else {
                print("Error: current scene '\(engine.state.currentSceneID)' not found.")
                break
            }

            print("\n[\(scene.title)]")
            print(engine.renderedSceneText(scene))

            let displayChoices = engine.visibleChoices(for: scene)

            if displayChoices.isEmpty {
                print("\nNo choices available. The adventure ends here.")
                break
            }

            print("\nChoices:")
            for (index, item) in displayChoices.enumerated() {
                if item.enabled {
                    print("\(index + 1). \(item.choice.text)")
                } else {
                    print("\(index + 1). [Locked] \(item.choice.text) (\(item.disabledReason ?? "Unavailable"))")
                }
            }

            print("\n> ", terminator: "")
            guard let input = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines), !input.isEmpty else {
                continue
            }

            switch input {
            case ":quit", ":q", "quit", "exit":
                print("Exiting.")
                return
            case ":state":
                printState(engine.state)
                continue
            case ":save":
                do {
                    try SaveSystem.save(engine.state, to: savePath)
                    print("Saved to \(savePath)")
                } catch {
                    print("Save failed: \(error)")
                }
                continue
            case ":load":
                do {
                    let loaded = try SaveSystem.load(from: savePath)
                    engine = GameEngine(adventure: adventure, state: loaded)
                    print("Loaded from \(savePath)")
                } catch {
                    print("Load failed: \(error)")
                }
                continue
            default:
                break
            }

            guard let index = Int(input), index > 0, index <= displayChoices.count else {
                print("Enter a valid choice number or command.")
                continue
            }

            let selection = displayChoices[index - 1]
            if !selection.enabled {
                print(selection.disabledReason ?? "That choice is currently locked.")
                continue
            }

            do {
                try engine.apply(choice: selection.choice)
            } catch {
                print("Could not apply choice effects: \(error)")
            }
        }
    }

    private static func printState(_ state: GameState) {
        print("Stats: \(state.stats)")
        print("Inventory: \(state.inventory.sorted())")
        print("Flags: \(state.flags)")
        print("Current Scene: \(state.currentSceneID)")
    }
}
