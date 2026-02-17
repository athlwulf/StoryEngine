import Foundation

enum EffectError: Error, CustomStringConvertible {
    case invalidEffect(String)

    var description: String {
        switch self {
        case .invalidEffect(let message):
            return "Invalid effect: \(message)"
        }
    }
}

struct EffectEngine {
    static func apply(_ effects: [String], to state: inout GameState) throws {
        for effect in effects {
            try applySingle(effect, to: &state)
        }
    }

    private static func applySingle(_ raw: String, to state: inout GameState) throws {
        let effect = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if effect.hasPrefix("add(") {
            let item = try parseSingleStringArgument(effect, functionName: "add")
            state.inventory.insert(item)
            return
        }

        if effect.hasPrefix("remove(") {
            let item = try parseSingleStringArgument(effect, functionName: "remove")
            state.inventory.remove(item)
            return
        }

        if effect.hasPrefix("flags.") {
            let parts = effect.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else {
                throw EffectError.invalidEffect("Malformed flag assignment '\(effect)'")
            }

            let lhs = String(parts[0])
            let rhs = String(parts[1]).lowercased()
            guard lhs.hasPrefix("flags.") else {
                throw EffectError.invalidEffect("Expected flags.<name> assignment")
            }

            let flagName = String(lhs.dropFirst("flags.".count))
            guard !flagName.isEmpty else {
                throw EffectError.invalidEffect("Flag name cannot be empty")
            }

            if rhs == "true" {
                state.flags[flagName] = true
            } else if rhs == "false" {
                state.flags[flagName] = false
            } else {
                throw EffectError.invalidEffect("Flag assignment must be true or false")
            }
            return
        }

        if effect.contains("+=") || effect.contains("-=") || effect.contains("=") {
            try applyStatMutation(effect, to: &state)
            return
        }

        throw EffectError.invalidEffect("Unknown effect '\(effect)'")
    }

    private static func applyStatMutation(_ effect: String, to state: inout GameState) throws {
        if let range = effect.range(of: "+=") {
            let key = effect[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let rawValue = effect[range.upperBound...].trimmingCharacters(in: .whitespaces)
            guard let delta = Int(rawValue) else {
                throw EffectError.invalidEffect("Expected integer after += in '\(effect)'")
            }
            state.stats[key, default: 0] += delta
            return
        }

        if let range = effect.range(of: "-=") {
            let key = effect[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let rawValue = effect[range.upperBound...].trimmingCharacters(in: .whitespaces)
            guard let delta = Int(rawValue) else {
                throw EffectError.invalidEffect("Expected integer after -= in '\(effect)'")
            }
            state.stats[key, default: 0] -= delta
            return
        }

        if let range = effect.range(of: "=") {
            let key = effect[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
            let rawValue = effect[range.upperBound...].trimmingCharacters(in: .whitespaces)
            guard let value = Int(rawValue) else {
                throw EffectError.invalidEffect("Expected integer after = in '\(effect)'")
            }
            state.stats[key] = value
            return
        }

        throw EffectError.invalidEffect("Malformed stat mutation '\(effect)'")
    }

    private static func parseSingleStringArgument(_ effect: String, functionName: String) throws -> String {
        let prefix = "\(functionName)("
        guard effect.hasPrefix(prefix), effect.hasSuffix(")") else {
            throw EffectError.invalidEffect("Malformed \(functionName) call")
        }

        let start = effect.index(effect.startIndex, offsetBy: prefix.count)
        let end = effect.index(before: effect.endIndex)
        var argument = String(effect[start..<end]).trimmingCharacters(in: .whitespaces)

        if (argument.hasPrefix("\"") && argument.hasSuffix("\"")) ||
            (argument.hasPrefix("'") && argument.hasSuffix("'")) {
            argument = String(argument.dropFirst().dropLast())
        }

        guard !argument.isEmpty else {
            throw EffectError.invalidEffect("\(functionName) requires a non-empty item name")
        }

        return argument
    }
}
