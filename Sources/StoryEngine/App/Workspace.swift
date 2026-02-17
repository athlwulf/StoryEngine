import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AdventureWorkspace: ObservableObject {
    @Published var adventure: Adventure
    @Published var selectedSceneID: String?
    @Published var fileURL: URL?
    @Published var statusMessage: String = "Loaded bundled sample adventure"
    @Published var validationErrors: [String] = []
    @Published private(set) var canUndo: Bool = false
    @Published private(set) var canRedo: Bool = false

    private var undoStack: [WorkspaceSnapshot] = []
    private var redoStack: [WorkspaceSnapshot] = []
    private var autosaveWorkItem: DispatchWorkItem?
    private let autosaveURL: URL

    init() {
        self.autosaveURL = Self.makeAutosaveURL()

        if let autosaved = try? AdventureStore.load(from: autosaveURL) {
            self.adventure = autosaved
            self.selectedSceneID = autosaved.scenes.first?.id
            self.fileURL = nil
            self.statusMessage = "Restored autosave"
        } else if let bundled = try? AdventureStore.loadBundled() {
            self.adventure = bundled
            self.selectedSceneID = bundled.scenes.first?.id
            self.fileURL = nil
        } else {
            let starter = AdventureStore.starterAdventure()
            self.adventure = starter
            self.selectedSceneID = starter.scenes.first?.id
            self.fileURL = nil
            self.statusMessage = "Using starter template"
        }

        self.validationErrors = AdventureValidator.validate(adventure)
        refreshHistoryFlags()
    }

    var selectedScene: Scene? {
        guard let selectedSceneID else { return nil }
        return adventure.scenes.first { $0.id == selectedSceneID }
    }

    func sceneIndex(for sceneID: String?) -> Int? {
        guard let sceneID else { return nil }
        return adventure.scenes.firstIndex { $0.id == sceneID }
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot())
        restore(previous, status: "Undo")
        refreshHistoryFlags()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot())
        restore(next, status: "Redo")
        refreshHistoryFlags()
    }

    func adventureBinding<T>(for keyPath: WritableKeyPath<Adventure, T>) -> Binding<T> {
        Binding {
            self.adventure[keyPath: keyPath]
        } set: { newValue in
            self.performEdit(status: nil) { state in
                state.adventure[keyPath: keyPath] = newValue
            }
        }
    }

    func sceneBinding<T>(sceneID: String, keyPath: WritableKeyPath<Scene, T>) -> Binding<T>? {
        guard let index = adventure.scenes.firstIndex(where: { $0.id == sceneID }) else {
            return nil
        }

        return Binding {
            self.adventure.scenes[index][keyPath: keyPath]
        } set: { newValue in
            self.performEdit(status: nil) { state in
                guard state.adventure.scenes.indices.contains(index) else { return }
                state.adventure.scenes[index][keyPath: keyPath] = newValue
            }
        }
    }

    func choiceBinding<T>(sceneID: String, choiceIndex: Int, keyPath: WritableKeyPath<Choice, T>) -> Binding<T>? {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex)
        else {
            return nil
        }

        return Binding {
            self.adventure.scenes[sceneIndex].choices[choiceIndex][keyPath: keyPath]
        } set: { newValue in
            self.performEdit(status: nil) { state in
                guard state.adventure.scenes.indices.contains(sceneIndex),
                      state.adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex)
                else { return }
                state.adventure.scenes[sceneIndex].choices[choiceIndex][keyPath: keyPath] = newValue
            }
        }
    }

    func textBlockBinding<T>(sceneID: String, blockIndex: Int, keyPath: WritableKeyPath<TextBlock, T>) -> Binding<T>? {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].textBlocks.indices.contains(blockIndex)
        else {
            return nil
        }

        return Binding {
            self.adventure.scenes[sceneIndex].textBlocks[blockIndex][keyPath: keyPath]
        } set: { newValue in
            self.performEdit(status: nil) { state in
                guard state.adventure.scenes.indices.contains(sceneIndex),
                      state.adventure.scenes[sceneIndex].textBlocks.indices.contains(blockIndex)
                else { return }
                state.adventure.scenes[sceneIndex].textBlocks[blockIndex][keyPath: keyPath] = newValue
            }
        }
    }

    func effectBinding(sceneID: String, choiceIndex: Int, effectIndex: Int) -> Binding<String>? {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex),
              adventure.scenes[sceneIndex].choices[choiceIndex].effects.indices.contains(effectIndex)
        else {
            return nil
        }

        return Binding {
            self.adventure.scenes[sceneIndex].choices[choiceIndex].effects[effectIndex]
        } set: { newValue in
            self.performEdit(status: nil) { state in
                guard state.adventure.scenes.indices.contains(sceneIndex),
                      state.adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex),
                      state.adventure.scenes[sceneIndex].choices[choiceIndex].effects.indices.contains(effectIndex)
                else { return }
                state.adventure.scenes[sceneIndex].choices[choiceIndex].effects[effectIndex] = newValue
            }
        }
    }

    func newAdventure() {
        let starter = AdventureStore.starterAdventure()
        replaceAll(with: starter, selectedSceneID: starter.scenes.first?.id, fileURL: nil, status: "Created new adventure")
    }

    func loadBundledSample() {
        do {
            let sample = try AdventureStore.loadBundled()
            replaceAll(with: sample, selectedSceneID: sample.scenes.first?.id, fileURL: nil, status: "Loaded bundled sample")
        } catch {
            statusMessage = "Failed to load bundled sample: \(error.localizedDescription)"
        }
    }

    func openAdventure() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]

        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let loaded = try AdventureStore.load(from: url)
            replaceAll(with: loaded, selectedSceneID: loaded.scenes.first?.id, fileURL: url, status: "Opened \(url.lastPathComponent)")
        } catch {
            statusMessage = "Failed to open file: \(error.localizedDescription)"
        }
    }

    func saveAdventure() {
        if let fileURL {
            writeAdventure(to: fileURL)
            return
        }
        saveAdventureAs()
    }

    func saveAdventureAs() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(adventure.id.isEmpty ? "adventure" : adventure.id).json"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        fileURL = url
        writeAdventure(to: url)
    }

    func exportAdventurePackage() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let directoryURL = panel.url else { return }

        do {
            let packageURL = try AdventureStore.exportPackage(adventure, to: directoryURL)
            statusMessage = "Exported package: \(packageURL.lastPathComponent)"
        } catch {
            statusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    func addScene() {
        performEdit(status: nil) { state in
            let base = "scene"
            var index = state.adventure.scenes.count + 1
            var candidate = "\(base)-\(index)"
            let ids = Set(state.adventure.scenes.map(\ .id))

            while ids.contains(candidate) {
                index += 1
                candidate = "\(base)-\(index)"
            }

            let newScene = Scene(id: candidate, title: "New Scene", text: "Describe what happens here.", choices: [])
            state.adventure.scenes.append(newScene)
            state.selectedSceneID = newScene.id
            state.statusMessage = "Added scene '\(newScene.id)'"
        }
    }

    func duplicateScene(sceneID: String) {
        guard let sourceIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }) else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sourceIndex) else { return }

            var duplicated = state.adventure.scenes[sourceIndex]
            let ids = Set(state.adventure.scenes.map(\ .id))

            var suffix = 1
            var candidate = "\(duplicated.id)-copy"
            while ids.contains(candidate) {
                suffix += 1
                candidate = "\(duplicated.id)-copy-\(suffix)"
            }

            duplicated.id = candidate
            duplicated.title = "\(duplicated.title) Copy"

            state.adventure.scenes.append(duplicated)
            state.selectedSceneID = duplicated.id
            state.statusMessage = "Duplicated scene '\(sceneID)'"
        }
    }

    func deleteScene(sceneID: String) {
        guard adventure.scenes.count > 1 else {
            statusMessage = "At least one scene is required"
            return
        }

        performEdit(status: nil) { state in
            guard let index = state.adventure.scenes.firstIndex(where: { $0.id == sceneID }) else { return }
            state.adventure.scenes.remove(at: index)

            if state.adventure.startSceneID == sceneID,
               let firstID = state.adventure.scenes.first?.id {
                state.adventure.startSceneID = firstID
            }

            for sceneIndex in state.adventure.scenes.indices {
                state.adventure.scenes[sceneIndex].choices.removeAll { $0.toSceneID == sceneID }
            }

            state.selectedSceneID = state.adventure.scenes.first?.id
            state.statusMessage = "Deleted scene '\(sceneID)'"
        }
    }

    func addChoice(to sceneID: String) {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }) else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sceneIndex) else { return }
            let destination = state.adventure.scenes[sceneIndex].id
            let choice = Choice(id: UUID().uuidString, text: "New Choice", toSceneID: destination, condition: nil, effects: [])
            state.adventure.scenes[sceneIndex].choices.append(choice)
        }
    }

    func removeChoice(from sceneID: String, at choiceIndex: Int) {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex)
        else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sceneIndex),
                  state.adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex)
            else { return }
            state.adventure.scenes[sceneIndex].choices.remove(at: choiceIndex)
        }
    }

    func addTextBlock(to sceneID: String) {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }) else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sceneIndex) else { return }
            state.adventure.scenes[sceneIndex].textBlocks.append(TextBlock(condition: nil, text: "Conditional scene text"))
        }
    }

    func removeTextBlock(from sceneID: String, at blockIndex: Int) {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].textBlocks.indices.contains(blockIndex)
        else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sceneIndex),
                  state.adventure.scenes[sceneIndex].textBlocks.indices.contains(blockIndex)
            else { return }
            state.adventure.scenes[sceneIndex].textBlocks.remove(at: blockIndex)
        }
    }

    func addEffect(to sceneID: String, choiceIndex: Int) {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex)
        else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sceneIndex),
                  state.adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex)
            else { return }
            state.adventure.scenes[sceneIndex].choices[choiceIndex].effects.append("gold += 1")
        }
    }

    func removeEffect(from sceneID: String, choiceIndex: Int, effectIndex: Int) {
        guard let sceneIndex = adventure.scenes.firstIndex(where: { $0.id == sceneID }),
              adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex),
              adventure.scenes[sceneIndex].choices[choiceIndex].effects.indices.contains(effectIndex)
        else { return }

        performEdit(status: nil) { state in
            guard state.adventure.scenes.indices.contains(sceneIndex),
                  state.adventure.scenes[sceneIndex].choices.indices.contains(choiceIndex),
                  state.adventure.scenes[sceneIndex].choices[choiceIndex].effects.indices.contains(effectIndex)
            else { return }
            state.adventure.scenes[sceneIndex].choices[choiceIndex].effects.remove(at: effectIndex)
        }
    }

    func setInventory(from text: String) {
        let values = text
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        performEdit(status: nil) { state in
            state.adventure.initialState.inventory = values
        }
    }

    func setStats(_ stats: [String: Int]) {
        performEdit(status: nil) { state in
            state.adventure.initialState.stats = stats
        }
    }

    func setFlags(_ flags: [String: Bool]) {
        performEdit(status: nil) { state in
            state.adventure.initialState.flags = flags
        }
    }

    private func performEdit(status: String?, _ mutation: (inout WorkspaceSnapshot) -> Void) {
        let before = snapshot()
        var after = before
        mutation(&after)

        guard before != after else { return }

        pushUndo(before)
        redoStack.removeAll()
        applySnapshot(after, status: status)
        refreshHistoryFlags()
    }

    private func replaceAll(with adventure: Adventure, selectedSceneID: String?, fileURL: URL?, status: String) {
        undoStack.removeAll()
        redoStack.removeAll()

        let replacement = WorkspaceSnapshot(
            adventure: adventure,
            selectedSceneID: selectedSceneID,
            fileURL: fileURL,
            statusMessage: status
        )
        applySnapshot(replacement, status: status)
        refreshHistoryFlags()
    }

    private func restore(_ snapshot: WorkspaceSnapshot, status: String) {
        applySnapshot(snapshot, status: status)
    }

    private func snapshot() -> WorkspaceSnapshot {
        WorkspaceSnapshot(
            adventure: adventure,
            selectedSceneID: selectedSceneID,
            fileURL: fileURL,
            statusMessage: statusMessage
        )
    }

    private func applySnapshot(_ snapshot: WorkspaceSnapshot, status: String?) {
        adventure = snapshot.adventure
        selectedSceneID = snapshot.selectedSceneID
        fileURL = snapshot.fileURL
        statusMessage = status ?? snapshot.statusMessage
        revalidate()
        scheduleAutosave()
    }

    private func pushUndo(_ value: WorkspaceSnapshot) {
        undoStack.append(value)
        if undoStack.count > 200 {
            undoStack.removeFirst(undoStack.count - 200)
        }
    }

    private func refreshHistoryFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private func writeAdventure(to url: URL) {
        do {
            try AdventureStore.save(adventure, to: url)
            statusMessage = "Saved \(url.lastPathComponent)"
        } catch {
            statusMessage = "Save failed: \(error.localizedDescription)"
        }
    }

    private func revalidate() {
        validationErrors = AdventureValidator.validate(adventure)
    }

    private func scheduleAutosave() {
        autosaveWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            do {
                try AdventureStore.save(self.adventure, to: self.autosaveURL)
            } catch {
                self.statusMessage = "Autosave failed: \(error.localizedDescription)"
            }
        }

        autosaveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private static func makeAutosaveURL() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let folder = base.appendingPathComponent("StoryEngine", isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("autosave-adventure.json")
    }
}

private struct WorkspaceSnapshot: Equatable {
    var adventure: Adventure
    var selectedSceneID: String?
    var fileURL: URL?
    var statusMessage: String
}
