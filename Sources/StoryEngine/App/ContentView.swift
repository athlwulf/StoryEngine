import SwiftUI

struct ContentView: View {
    @StateObject private var workspace = AdventureWorkspace()
    @State private var activeTab: Tab = .editor
    @StateObject private var playSessionHolder = PlaySessionHolder()

    enum Tab: String {
        case editor = "Editor"
        case runner = "Runner"
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            TabView(selection: $activeTab) {
                AdventureEditorView(workspace: workspace)
                    .tabItem { Label("Editor", systemImage: "square.and.pencil") }
                    .tag(Tab.editor)

                AdventureRunnerView(workspace: workspace, holder: playSessionHolder)
                    .tabItem { Label("Runner", systemImage: "play.circle") }
                    .tag(Tab.runner)
            }
        }
        .frame(minWidth: 1180, minHeight: 760)
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            Text("StoryEngine Studio")
                .font(.title3.bold())

            Spacer()

            Button("New") { workspace.newAdventure() }
            Button("Load Sample") { workspace.loadBundledSample() }
            Button("Open") { workspace.openAdventure() }
            Button("Save") { workspace.saveAdventure() }
            Button("Save As") { workspace.saveAdventureAs() }
            Button("Export") { workspace.exportAdventurePackage() }

            Divider()
                .frame(height: 18)

            Button("Undo") { workspace.undo() }
                .disabled(!workspace.canUndo)
                .keyboardShortcut("z", modifiers: [.command])
            Button("Redo") { workspace.redo() }
                .disabled(!workspace.canRedo)
                .keyboardShortcut("z", modifiers: [.command, .shift])

            Button("Run") {
                playSessionHolder.session = PlaySession(adventure: workspace.adventure)
                activeTab = .runner
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [Color.teal.opacity(0.22), Color.blue.opacity(0.16)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(alignment: .bottomLeading) {
            Text(workspace.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
        }
    }
}

@MainActor
final class PlaySessionHolder: ObservableObject {
    @Published var session: PlaySession?
}

struct AdventureEditorView: View {
    @ObservedObject var workspace: AdventureWorkspace

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 10) {
                HStack {
                    Text("Scenes")
                        .font(.headline)
                    Spacer()
                    Button {
                        workspace.addScene()
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }

                List(selection: $workspace.selectedSceneID) {
                    ForEach(workspace.adventure.scenes) { scene in
                        SceneListItem(scene: scene, choiceCount: scene.choices.count)
                            .tag(scene.id)
                            .contextMenu {
                                Button("Duplicate") { workspace.duplicateScene(sceneID: scene.id) }
                                Button("Delete", role: .destructive) { workspace.deleteScene(sceneID: scene.id) }
                            }
                    }
                }
                .listStyle(.inset)

                ValidationSummary(errors: workspace.validationErrors)
            }
            .padding(12)
        } detail: {
            if let selectedSceneID = workspace.selectedSceneID,
               workspace.sceneIndex(for: selectedSceneID) != nil {
                HSplitView {
                    SceneEditorPanel(workspace: workspace, sceneID: selectedSceneID)
                        .frame(minWidth: 650)
                    SceneGraphPanel(adventure: workspace.adventure, selectedSceneID: selectedSceneID)
                        .frame(minWidth: 380)
                }
            } else {
                PlaceholderPanel(
                    title: "Select a Scene",
                    systemImage: "list.bullet.rectangle",
                    detail: "Choose a scene to edit adventure content."
                )
            }
        }
    }
}

struct SceneListItem: View {
    let scene: Scene
    let choiceCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(scene.title.isEmpty ? "Untitled Scene" : scene.title)
                .font(.headline)
            Text(scene.id)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                Label("\(choiceCount)", systemImage: "arrow.triangle.branch")
                    .font(.caption2)
                if !scene.textBlocks.isEmpty {
                    Label("\(scene.textBlocks.count)", systemImage: "text.badge.star")
                        .font(.caption2)
                }
            }
            .foregroundStyle(.secondary)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.blue.opacity(0.06))
        )
    }
}

struct ValidationSummary: View {
    let errors: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: errors.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(errors.isEmpty ? .green : .orange)
                Text(errors.isEmpty ? "Validation clean" : "\(errors.count) issue(s)")
                    .font(.subheadline.weight(.semibold))
            }

            if let first = errors.first {
                Text(first)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            } else {
                Text("No structural or rule errors found.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct SceneEditorPanel: View {
    @ObservedObject var workspace: AdventureWorkspace
    let sceneID: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                adventureBasics
                Divider()
                sceneBasics
                Divider()
                textBlocksSection
                Divider()
                choicesSection
                Spacer(minLength: 20)
            }
            .padding(20)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var adventureBasics: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Adventure")
                .font(.title3.bold())

            HStack(spacing: 12) {
                LabeledField(label: "ID", text: workspace.adventureBinding(for: \ .id))
                LabeledField(label: "Title", text: workspace.adventureBinding(for: \ .title))
                LabeledField(label: "Start Scene", text: workspace.adventureBinding(for: \ .startSceneID))
            }

            HStack(spacing: 12) {
                DictionaryNumberField(title: "Stats", dictionary: workspace.adventure.initialState.stats) { newValue in
                    workspace.setStats(newValue)
                }
                DictionaryBoolField(title: "Flags", dictionary: workspace.adventure.initialState.flags) { newValue in
                    workspace.setFlags(newValue)
                }
                InventoryField(items: workspace.adventure.initialState.inventory) { text in
                    workspace.setInventory(from: text)
                }
            }
        }
    }

    private var sceneBasics: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Scene")
                .font(.title3.bold())

            if let titleBinding = workspace.sceneBinding(sceneID: sceneID, keyPath: \ .title),
               let idBinding = workspace.sceneBinding(sceneID: sceneID, keyPath: \ .id),
               let textBinding = workspace.sceneBinding(sceneID: sceneID, keyPath: \ .text) {
                HStack(spacing: 12) {
                    LabeledField(label: "Scene ID", text: idBinding)
                    LabeledField(label: "Title", text: titleBinding)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Narrative Text")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextEditor(text: textBinding)
                        .font(.body)
                        .frame(minHeight: 120)
                        .padding(6)
                        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private var textBlocksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Conditional Text Blocks")
                    .font(.headline)
                Spacer()
                Button {
                    workspace.addTextBlock(to: sceneID)
                } label: {
                    Label("Add Block", systemImage: "plus")
                }
            }

            if let scene = workspace.selectedScene {
                ForEach(Array(scene.textBlocks.enumerated()), id: \ .element.id) { index, _ in
                    TextBlockEditor(workspace: workspace, sceneID: sceneID, blockIndex: index)
                }
            }
        }
    }

    private var choicesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Choices")
                    .font(.headline)
                Spacer()
                Button {
                    workspace.addChoice(to: sceneID)
                } label: {
                    Label("Add Choice", systemImage: "plus")
                }
            }

            if let scene = workspace.selectedScene {
                ForEach(Array(scene.choices.enumerated()), id: \ .element.id) { index, _ in
                    ChoiceEditor(
                        workspace: workspace,
                        sceneID: sceneID,
                        choiceIndex: index,
                        sceneIDs: workspace.adventure.scenes.map(\ .id)
                    )
                }
            }
        }
    }
}

struct TextBlockEditor: View {
    @ObservedObject var workspace: AdventureWorkspace
    let sceneID: String
    let blockIndex: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Block \(blockIndex + 1)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Remove", role: .destructive) {
                    workspace.removeTextBlock(from: sceneID, at: blockIndex)
                }
            }

            if let conditionBinding = workspace.textBlockBinding(sceneID: sceneID, blockIndex: blockIndex, keyPath: \ .condition),
               let textBinding = workspace.textBlockBinding(sceneID: sceneID, blockIndex: blockIndex, keyPath: \ .text) {
                TextField("Condition (optional)", text: optionalString(conditionBinding))
                    .textFieldStyle(.roundedBorder)

                TextEditor(text: textBinding)
                    .frame(minHeight: 70)
                    .padding(6)
                    .background(.quinary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ChoiceEditor: View {
    @ObservedObject var workspace: AdventureWorkspace
    let sceneID: String
    let choiceIndex: Int
    let sceneIDs: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Choice \(choiceIndex + 1)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Remove", role: .destructive) {
                    workspace.removeChoice(from: sceneID, at: choiceIndex)
                }
            }

            if let textBinding = workspace.choiceBinding(sceneID: sceneID, choiceIndex: choiceIndex, keyPath: \ .text),
               let conditionBinding = workspace.choiceBinding(sceneID: sceneID, choiceIndex: choiceIndex, keyPath: \ .condition),
               let toBinding = workspace.choiceBinding(sceneID: sceneID, choiceIndex: choiceIndex, keyPath: \ .toSceneID) {
                TextField("Choice text", text: textBinding)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 12) {
                    Picker("Destination", selection: toBinding) {
                        ForEach(sceneIDs, id: \ .self) { sceneID in
                            Text(sceneID).tag(sceneID)
                        }
                    }

                    TextField("Condition (optional)", text: optionalString(conditionBinding))
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Effects")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            workspace.addEffect(to: sceneID, choiceIndex: choiceIndex)
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .buttonStyle(.borderless)
                    }

                    let effects = workspace.selectedScene?.choices[safe: choiceIndex]?.effects ?? []
                    ForEach(effects.indices, id: \ .self) { effectIndex in
                        HStack {
                            if let effectBinding = workspace.effectBinding(sceneID: sceneID, choiceIndex: choiceIndex, effectIndex: effectIndex) {
                                TextField("effect", text: effectBinding)
                                    .textFieldStyle(.roundedBorder)
                            }

                            Button {
                                workspace.removeEffect(from: sceneID, choiceIndex: choiceIndex, effectIndex: effectIndex)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct SceneGraphPanel: View {
    let adventure: Adventure
    let selectedSceneID: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Adventure Map")
                .font(.title3.bold())
            Text("Visual graph of scene links")
                .font(.caption)
                .foregroundStyle(.secondary)

            SceneGraphCanvas(adventure: adventure, selectedSceneID: selectedSceneID)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    LinearGradient(colors: [.mint.opacity(0.2), .blue.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14)
                )
        }
        .padding(14)
    }
}

struct SceneGraphCanvas: View {
    let adventure: Adventure
    let selectedSceneID: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(adventure.scenes) { scene in
                    sceneNode(for: scene)
                }
            }
            .padding(10)
        }
    }

    private func sceneNode(for scene: Scene) -> some View {
        let isSelected = scene.id == selectedSceneID

        return VStack(alignment: .leading, spacing: 6) {
            Text(scene.title.isEmpty ? "Untitled" : scene.title)
                .font(.subheadline.bold())
                .lineLimit(1)
            Text(scene.id)
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)

            Divider()

            ForEach(scene.choices.prefix(3), id: \.id) { choice in
                HStack(spacing: 4) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(choice.toSceneID)
                        .font(.caption2.monospaced())
                }
            }

            if scene.choices.count > 3 {
                Text("+\(scene.choices.count - 3) more links")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSelected ? Color.teal.opacity(0.2) : Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.teal : Color.gray.opacity(0.35), lineWidth: isSelected ? 2 : 1)
        }
    }
}

struct AdventureRunnerView: View {
    @ObservedObject var workspace: AdventureWorkspace
    @ObservedObject var holder: PlaySessionHolder

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Adventure Runner")
                    .font(.title2.bold())
                Spacer()
                Button("Start from Current Adventure") {
                    holder.session = PlaySession(adventure: workspace.adventure)
                }
                .buttonStyle(.borderedProminent)
            }

            if let session = holder.session {
                RunnerSessionView(session: session)
            } else {
                PlaceholderPanel(
                    title: "No Session",
                    systemImage: "play.circle",
                    detail: "Click \"Start from Current Adventure\" to run and playtest your adventure."
                )
            }
        }
        .padding(18)
    }
}

struct RunnerSessionView: View {
    @ObservedObject var session: PlaySession

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(session.currentScene?.title ?? "Missing Scene")
                        .font(.title3.bold())
                    Spacer()
                    Button("Restart") {
                        session.restart()
                    }
                }

                ScrollView {
                    Text(session.renderedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Choices")
                        .font(.headline)
                    ForEach(Array(session.displayChoices.enumerated()), id: \ .offset) { _, displayChoice in
                        Button {
                            session.choose(displayChoice)
                        } label: {
                            HStack {
                                Image(systemName: displayChoice.enabled ? "arrow.right.circle.fill" : "lock.fill")
                                Text(displayChoice.choice.text)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(!displayChoice.enabled)
                    }
                }

                Text(session.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Live State")
                    .font(.headline)

                InfoCard(title: "Current Scene", value: session.state.currentSceneID)
                InfoCard(title: "Stats", value: session.state.stats.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", "))
                InfoCard(title: "Inventory", value: session.state.inventory.sorted().joined(separator: ", "))
                InfoCard(title: "Flags", value: session.state.flags.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", "))
            }
            .frame(width: 330)
        }
    }
}

struct InfoCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "-" : value)
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct LabeledField: View {
    let label: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField(label, text: $text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

struct DictionaryNumberField: View {
    let title: String
    let dictionary: [String: Int]
    let onCommit: ([String: Int]) -> Void
    @State private var draft: String = ""

    var body: some View {
        editor
            .onAppear {
                draft = dictionary.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
            }
            .onChange(of: dictionary) { _ in
                draft = dictionary.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
            }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("key=1, other=2", text: $draft)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    onCommit(parsePairs(from: draft))
                }
        }
    }

    private func parsePairs(from text: String) -> [String: Int] {
        var output: [String: Int] = [:]
        for pair in text.split(separator: ",") {
            let components = pair.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if components.count == 2, let value = Int(components[1]), !components[0].isEmpty {
                output[components[0]] = value
            }
        }
        return output
    }
}

struct DictionaryBoolField: View {
    let title: String
    let dictionary: [String: Bool]
    let onCommit: ([String: Bool]) -> Void
    @State private var draft: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("flag=true, door_open=false", text: $draft)
                .textFieldStyle(.roundedBorder)
                .onAppear {
                    draft = dictionary.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
                }
                .onChange(of: dictionary) { _ in
                    draft = dictionary.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: ", ")
                }
                .onSubmit {
                    onCommit(parsePairs(from: draft))
                }
        }
    }

    private func parsePairs(from text: String) -> [String: Bool] {
        var output: [String: Bool] = [:]
        for pair in text.split(separator: ",") {
            let components = pair.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if components.count == 2, !components[0].isEmpty {
                let lowered = components[1].lowercased()
                if lowered == "true" {
                    output[components[0]] = true
                } else if lowered == "false" {
                    output[components[0]] = false
                }
            }
        }
        return output
    }
}

struct InventoryField: View {
    let items: [String]
    let onCommit: (String) -> Void
    @State private var draft: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Inventory")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("rope, lantern", text: $draft)
                .textFieldStyle(.roundedBorder)
                .onAppear { draft = items.joined(separator: ", ") }
                .onChange(of: items) { _ in draft = items.joined(separator: ", ") }
                .onSubmit { onCommit(draft) }
        }
    }
}

private func optionalString(_ source: Binding<String?>, fallback: String = "") -> Binding<String> {
    Binding<String>(
        get: { source.wrappedValue ?? fallback },
        set: { source.wrappedValue = $0.isEmpty ? nil : $0 }
    )
}

struct PlaceholderPanel: View {
    let title: String
    let systemImage: String
    let detail: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title3.bold())
            Text(detail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.quaternary.opacity(0.2))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}
