import Foundation

struct AdventureValidator {
    static func validate(_ adventure: Adventure) -> [String] {
        var errors: [String] = []
        let scenesByID = Dictionary(uniqueKeysWithValues: adventure.scenes.map { ($0.id, $0) })

        if scenesByID[adventure.startSceneID] == nil {
            errors.append("startSceneId '\(adventure.startSceneID)' does not exist")
        }

        let duplicates = Set(adventure.scenes.map(\ .id)).count != adventure.scenes.count
        if duplicates {
            errors.append("Duplicate scene IDs detected")
        }

        var validationState = AdventureStore.initialGameState(for: adventure)

        for scene in adventure.scenes {
            for block in scene.textBlocks {
                if let condition = block.condition {
                    do {
                        _ = try ConditionEvaluator.evaluate(condition, state: validationState)
                    } catch {
                        errors.append("Scene '\(scene.id)' has invalid text block condition '\(condition)': \(error)")
                    }
                }
            }

            for choice in scene.choices {
                if scenesByID[choice.toSceneID] == nil {
                    errors.append("Scene '\(scene.id)' choice '\(choice.id)' points to missing scene '\(choice.toSceneID)'")
                }

                if let condition = choice.condition {
                    do {
                        _ = try ConditionEvaluator.evaluate(condition, state: validationState)
                    } catch {
                        errors.append("Scene '\(scene.id)' choice '\(choice.id)' has invalid condition '\(condition)': \(error)")
                    }
                }

                do {
                    var trial = validationState
                    try EffectEngine.apply(choice.effects, to: &trial)
                } catch {
                    errors.append("Scene '\(scene.id)' choice '\(choice.id)' has invalid effect list \(choice.effects): \(error)")
                }
            }

            validationState.currentSceneID = scene.id
        }

        return errors
    }
}
