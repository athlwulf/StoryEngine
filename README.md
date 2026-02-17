# StoryEngine Studio

StoryEngine is a macOS SwiftUI creator tool for building and playtesting JSON text adventures.

## Features

- Create a new adventure from a starter template
- Load the bundled sample adventure (`Harbor of Echoes`)
- Open and edit existing adventure JSON files
- Scene management: add, duplicate, delete scenes
- Choice management: destination links, conditions, effects
- Conditional text blocks per scene
- Initial state editing (stats, inventory, flags)
- Undo/redo editing history (`Cmd+Z`, `Shift+Cmd+Z`)
- Debounced autosave with restore on next launch
- Built-in validation feedback (broken links, expression/effect errors)
- In-app runner to play the adventure from current edits
- Save / Save As to adventure JSON
- Export Adventure Package (portable folder with `adventure.json`, `manifest.json`, `README.md`)

## Open In Xcode

1. Open `/Users/donaldjordan/Development/StoryEngine/Package.swift` in Xcode.
2. Select the `StoryEngine` executable scheme.
3. Run.

## Run From Terminal

```bash
swift run StoryEngine
```

This launches the SwiftUI app.

## Adventure JSON

Main sample file:
`/Users/donaldjordan/Development/StoryEngine/Sources/StoryEngine/Resources/adventure.json`

Core fields:

- `id`, `title`, `startSceneId`
- `initialState.stats`, `initialState.inventory`, `initialState.flags`
- `scenes[]`
- `choices[]` with optional `condition` and `effects`

Condition example:

```json
"condition": "wits >= 4 && has('rope')"
```

Effects example:

```json
"effects": ["gold -= 2", "flags.opened_gate = true", "add('rope')"]
```
