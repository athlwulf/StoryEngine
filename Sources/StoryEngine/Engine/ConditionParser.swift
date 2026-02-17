import Foundation

enum ConditionError: Error, CustomStringConvertible {
    case unexpectedToken(String)
    case invalidExpression(String)

    var description: String {
        switch self {
        case .unexpectedToken(let token):
            return "Unexpected token: \(token)"
        case .invalidExpression(let message):
            return "Invalid expression: \(message)"
        }
    }
}

private enum Token: Equatable {
    case identifier(String)
    case number(Int)
    case bool(Bool)
    case string(String)
    case and
    case or
    case not
    case leftParen
    case rightParen
    case comma
    case equal
    case notEqual
    case greater
    case greaterOrEqual
    case less
    case lessOrEqual
    case end
}

private final class Lexer {
    private let chars: [Character]
    private var index: Int = 0

    init(_ input: String) {
        self.chars = Array(input)
    }

    func nextToken() throws -> Token {
        skipWhitespace()

        guard index < chars.count else {
            return .end
        }

        let c = chars[index]

        if c.isLetter || c == "_" {
            return readIdentifier()
        }

        if c.isNumber || c == "-" {
            return try readNumber()
        }

        if c == "\"" || c == "'" {
            return try readString()
        }

        if match("&&") { return .and }
        if match("||") { return .or }
        if match("!=") { return .notEqual }
        if match("==") { return .equal }
        if match(">=") { return .greaterOrEqual }
        if match("<=") { return .lessOrEqual }

        switch c {
        case "!":
            index += 1
            return .not
        case "(":
            index += 1
            return .leftParen
        case ")":
            index += 1
            return .rightParen
        case ",":
            index += 1
            return .comma
        case ">":
            index += 1
            return .greater
        case "<":
            index += 1
            return .less
        default:
            throw ConditionError.unexpectedToken(String(c))
        }
    }

    private func skipWhitespace() {
        while index < chars.count && chars[index].isWhitespace {
            index += 1
        }
    }

    private func readIdentifier() -> Token {
        let start = index
        while index < chars.count && (chars[index].isLetter || chars[index].isNumber || chars[index] == "_") {
            index += 1
        }

        let value = String(chars[start..<index])
        switch value.lowercased() {
        case "true": return .bool(true)
        case "false": return .bool(false)
        default: return .identifier(value)
        }
    }

    private func readNumber() throws -> Token {
        let start = index
        if chars[index] == "-" { index += 1 }

        var hasDigit = false
        while index < chars.count && chars[index].isNumber {
            hasDigit = true
            index += 1
        }

        guard hasDigit else {
            throw ConditionError.invalidExpression("Expected digits after '-'")
        }

        let raw = String(chars[start..<index])
        guard let number = Int(raw) else {
            throw ConditionError.invalidExpression("Invalid number '\(raw)'")
        }
        return .number(number)
    }

    private func readString() throws -> Token {
        let quote = chars[index]
        index += 1
        let start = index

        while index < chars.count && chars[index] != quote {
            index += 1
        }

        guard index < chars.count else {
            throw ConditionError.invalidExpression("Unterminated string literal")
        }

        let value = String(chars[start..<index])
        index += 1
        return .string(value)
    }

    private func match(_ pattern: String) -> Bool {
        let end = index + pattern.count
        guard end <= chars.count else { return false }

        if String(chars[index..<end]) == pattern {
            index = end
            return true
        }

        return false
    }
}

private indirect enum Expr {
    case bool(Bool)
    case int(Int)
    case string(String)
    case identifier(String)
    case not(Expr)
    case and(Expr, Expr)
    case or(Expr, Expr)
    case compare(Expr, Comparator, Expr)
    case call(String, [Expr])
}

private enum Comparator {
    case eq
    case ne
    case gt
    case gte
    case lt
    case lte
}

struct ConditionEvaluator {
    static func evaluate(_ input: String, state: GameState) throws -> Bool {
        let parser = Parser(input: input)
        let expr = try parser.parse()
        let value = try eval(expr, state: state)

        if case .bool(let result) = value {
            return result
        }

        throw ConditionError.invalidExpression("Condition did not resolve to a boolean")
    }

    private enum Value {
        case bool(Bool)
        case int(Int)
        case string(String)
    }

    private static func eval(_ expr: Expr, state: GameState) throws -> Value {
        switch expr {
        case .bool(let value):
            return .bool(value)
        case .int(let value):
            return .int(value)
        case .string(let value):
            return .string(value)
        case .identifier(let name):
            if let stat = state.stats[name] {
                return .int(stat)
            }
            if let flag = state.flags[name] {
                return .bool(flag)
            }
            return .bool(false)
        case .not(let inner):
            let value = try asBool(try eval(inner, state: state))
            return .bool(!value)
        case .and(let lhs, let rhs):
            let left = try asBool(try eval(lhs, state: state))
            if !left { return .bool(false) }
            let right = try asBool(try eval(rhs, state: state))
            return .bool(right)
        case .or(let lhs, let rhs):
            let left = try asBool(try eval(lhs, state: state))
            if left { return .bool(true) }
            let right = try asBool(try eval(rhs, state: state))
            return .bool(right)
        case .compare(let lhs, let op, let rhs):
            let lv = try eval(lhs, state: state)
            let rv = try eval(rhs, state: state)
            return .bool(try compare(lv, op: op, rv: rv))
        case .call(let name, let args):
            let lowered = name.lowercased()
            switch lowered {
            case "has":
                guard args.count == 1 else {
                    throw ConditionError.invalidExpression("has() expects one argument")
                }
                let item = try asString(try eval(args[0], state: state))
                return .bool(state.inventory.contains(item))
            case "flag":
                guard args.count == 1 else {
                    throw ConditionError.invalidExpression("flag() expects one argument")
                }
                let key = try asString(try eval(args[0], state: state))
                return .bool(state.flags[key] ?? false)
            case "stat":
                guard args.count == 1 else {
                    throw ConditionError.invalidExpression("stat() expects one argument")
                }
                let key = try asString(try eval(args[0], state: state))
                return .int(state.stats[key] ?? 0)
            default:
                throw ConditionError.invalidExpression("Unknown function '\(name)'")
            }
        }
    }

    private static func asBool(_ value: Value) throws -> Bool {
        if case .bool(let bool) = value { return bool }
        throw ConditionError.invalidExpression("Expected boolean value")
    }

    private static func asInt(_ value: Value) throws -> Int {
        if case .int(let int) = value { return int }
        throw ConditionError.invalidExpression("Expected integer value")
    }

    private static func asString(_ value: Value) throws -> String {
        if case .string(let string) = value { return string }
        throw ConditionError.invalidExpression("Expected string value")
    }

    private static func compare(_ lv: Value, op: Comparator, rv: Value) throws -> Bool {
        switch (lv, rv) {
        case (.int, .int):
            let left = try asInt(lv)
            let right = try asInt(rv)
            switch op {
            case .eq: return left == right
            case .ne: return left != right
            case .gt: return left > right
            case .gte: return left >= right
            case .lt: return left < right
            case .lte: return left <= right
            }
        case (.bool, .bool):
            let left = try asBool(lv)
            let right = try asBool(rv)
            switch op {
            case .eq: return left == right
            case .ne: return left != right
            default:
                throw ConditionError.invalidExpression("Only == and != are supported for booleans")
            }
        case (.string, .string):
            let left = try asString(lv)
            let right = try asString(rv)
            switch op {
            case .eq: return left == right
            case .ne: return left != right
            default:
                throw ConditionError.invalidExpression("Only == and != are supported for strings")
            }
        default:
            throw ConditionError.invalidExpression("Type mismatch in comparison")
        }
    }

    private final class Parser {
        private let lexer: Lexer
        private var current: Token = .end

        init(input: String) {
            self.lexer = Lexer(input)
        }

        func parse() throws -> Expr {
            current = try lexer.nextToken()
            let expr = try parseOr()
            if current != .end {
                throw ConditionError.unexpectedToken("\(current)")
            }
            return expr
        }

        private func parseOr() throws -> Expr {
            var expr = try parseAnd()
            while current == .or {
                current = try lexer.nextToken()
                expr = .or(expr, try parseAnd())
            }
            return expr
        }

        private func parseAnd() throws -> Expr {
            var expr = try parseEquality()
            while current == .and {
                current = try lexer.nextToken()
                expr = .and(expr, try parseEquality())
            }
            return expr
        }

        private func parseEquality() throws -> Expr {
            var expr = try parseUnary()
            while true {
                switch current {
                case .equal:
                    current = try lexer.nextToken()
                    expr = .compare(expr, .eq, try parseUnary())
                case .notEqual:
                    current = try lexer.nextToken()
                    expr = .compare(expr, .ne, try parseUnary())
                case .greater:
                    current = try lexer.nextToken()
                    expr = .compare(expr, .gt, try parseUnary())
                case .greaterOrEqual:
                    current = try lexer.nextToken()
                    expr = .compare(expr, .gte, try parseUnary())
                case .less:
                    current = try lexer.nextToken()
                    expr = .compare(expr, .lt, try parseUnary())
                case .lessOrEqual:
                    current = try lexer.nextToken()
                    expr = .compare(expr, .lte, try parseUnary())
                default:
                    return expr
                }
            }
        }

        private func parseUnary() throws -> Expr {
            if current == .not {
                current = try lexer.nextToken()
                return .not(try parseUnary())
            }
            return try parsePrimary()
        }

        private func parsePrimary() throws -> Expr {
            switch current {
            case .bool(let value):
                current = try lexer.nextToken()
                return .bool(value)
            case .number(let value):
                current = try lexer.nextToken()
                return .int(value)
            case .string(let value):
                current = try lexer.nextToken()
                return .string(value)
            case .identifier(let name):
                current = try lexer.nextToken()
                if current == .leftParen {
                    current = try lexer.nextToken()
                    var args: [Expr] = []
                    if current != .rightParen {
                        while true {
                            args.append(try parseOr())
                            if current == .comma {
                                current = try lexer.nextToken()
                                continue
                            }
                            break
                        }
                    }
                    guard current == .rightParen else {
                        throw ConditionError.invalidExpression("Expected ')' after function arguments")
                    }
                    current = try lexer.nextToken()
                    return .call(name, args)
                }
                return .identifier(name)
            case .leftParen:
                current = try lexer.nextToken()
                let expr = try parseOr()
                guard current == .rightParen else {
                    throw ConditionError.invalidExpression("Expected ')' after grouped expression")
                }
                current = try lexer.nextToken()
                return expr
            default:
                throw ConditionError.unexpectedToken("\(current)")
            }
        }
    }
}
