import Foundation

@MainActor
final class PlaySession: ObservableObject {
    @Published private(set) var state: GameState
    @Published private(set) var currentScene: Scene?
    @Published private(set) var renderedText: String = ""
    @Published private(set) var displayChoices: [DisplayChoice] = []
    @Published private(set) var statusMessage: String = ""

    private let adventure: Adventure
    private var engine: GameEngine

    init(adventure: Adventure) {
        self.adventure = adventure
        let initial = AdventureStore.initialGameState(for: adventure)
        self.state = initial
        self.engine = GameEngine(adventure: adventure, state: initial)
        refresh()
    }

    func restart() {
        let initial = AdventureStore.initialGameState(for: adventure)
        state = initial
        engine = GameEngine(adventure: adventure, state: initial)
        statusMessage = "Restarted from start scene"
        refresh()
    }

    func choose(_ displayChoice: DisplayChoice) {
        guard displayChoice.enabled else {
            statusMessage = displayChoice.disabledReason ?? "Choice unavailable"
            return
        }

        do {
            try engine.apply(choice: displayChoice.choice)
            statusMessage = "Moved to \(displayChoice.choice.toSceneID)"
            refresh()
        } catch {
            statusMessage = "Could not apply choice: \(error.localizedDescription)"
        }
    }

    private func refresh() {
        state = engine.state
        currentScene = engine.currentScene()

        if let currentScene {
            renderedText = engine.renderedSceneText(currentScene)
            displayChoices = engine.visibleChoices(for: currentScene)
        } else {
            renderedText = "Current scene not found."
            displayChoices = []
        }
    }
}
