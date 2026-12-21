import Foundation
import Accounting
import Position

public extension EntryCompilerParsing {
    @inlinable
    func parseKIABlock() throws -> (shares: KIAShares?, exclusion: String?) {
        try expect(.lBrace)

        var shares: KIAShares?
        var exclusion: String?

        while current != .rBrace && current != .eof {
            switch current {
            case .ident("shares"), .keyword("shares"):
                advance()
                shares = try parseKIASharesBlock()

            case .ident("excluded"), .keyword("excluded"):
                exclusion = try parseFreeTextBlock(named: "excluded")

            default:
                throw ParserError.unexpectedToken(
                    current,
                    expected: "shares or excluded",
                    at: loc()
                )
            }
        }

        try expect(.rBrace)

        guard shares != nil || exclusion != nil else {
            throw ParserError.unexpectedToken(
                current,
                expected: "kia shares or excluded block",
                at: loc()
            )
        }

        return (shares, exclusion)
    }

    @inlinable
    func parseKIASharesBlock() throws -> KIAShares {
        let place = loc()
        try expect(.lBrace)

        var declared: KIAShares.Raw?

        while current != .rBrace && current != .eof {
            guard declared == nil else {
                throw ParserError.unexpectedToken(current, expected: "one of percentage and amount", at: loc())
            }

            switch current {
            case .ident("percentage"), .keyword("percentage"):
                advance()
                declared = .percentages(try parseKIAParts { try expectPercentage() })

            case .ident("amount"), .keyword("amount"):
                advance()
                declared = .amounts(try parseKIAParts { try expectMoney() })

            default:
                throw ParserError.unexpectedToken(current, expected: "percentage or amount", at: loc())
            }
        }

        guard let declared else {
            throw ParserError.unexpectedToken(current, expected: "percentage or amount", at: loc())
        }

        try expect(.rBrace)

        do throws(KIAShares.Error) {
            return try KIAShares(declared)
        } catch {
            throw ParserError.invalid(error.errorDescription ?? "\(error)", at: place)
        }
    }

    @inlinable
    func parseKIAParts<Value: Codable & Hashable & Sendable>(
        _ value: () throws -> Value
    ) throws -> [KIAShares.Part<Value>] {
        try expect(.lBrace)

        var parts: [KIAShares.Part<Value>] = []

        while current != .rBrace && current != .eof {
            let owner = try parseEntityRefFlexible()
            try expect(.equals)
            parts.append(.init(owner: owner, value: try value()))
        }

        try expect(.rBrace)
        return parts
    }
}
