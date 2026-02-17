import Foundation

struct Renderer {
    static func render(_ input: String, state: GameState) -> String {
        let pattern = #"\{([a-zA-Z0-9_\.]+)\}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return input
        }

        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        let matches = regex.matches(in: input, range: range)

        var output = input
        for match in matches.reversed() {
            guard
                let whole = Range(match.range(at: 0), in: input),
                let tokenRange = Range(match.range(at: 1), in: input)
            else {
                continue
            }

            let token = String(input[tokenRange])
            let replacement = resolveToken(token, state: state)
            output.replaceSubrange(whole, with: replacement)
        }

        return output
    }

    private static func resolveToken(_ token: String, state: GameState) -> String {
        if token.hasPrefix("stats.") {
            let key = String(token.dropFirst("stats.".count))
            return String(state.stats[key] ?? 0)
        }

        if token.hasPrefix("flags.") {
            let key = String(token.dropFirst("flags.".count))
            return String(state.flags[key] ?? false)
        }

        if token == "inventory" {
            return state.inventory.sorted().joined(separator: ", ")
        }

        if token == "history_count" {
            return String(state.history.count)
        }

        return token
    }
}
