import Foundation
import Accounting

public extension EntryCompilerParsing {
    @inlinable
    func parseDepreciationBlock(
        meta: inout [String: String],
        tz: TimeZone
    ) throws -> DepreciationConfigDraft {
        guard current == .keyword("depreciation") || current == .ident("depreciation") else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation",
                at: loc()
            )
        }

        advance()
        try expect(.lBrace)

        var method: DepreciationMethod?
        var usefulLifeYears: Decimal?
        var residual: DepreciationResidual = .percentage(.zero)
        var accountRef: AccountRef?
        var contraRef: AccountRef?

        while current != .rBrace && current != .eof {
            if try parseDepreciationRollforward(into: &meta, tz: tz) {
                continue
            }

            if try parseResidualValue(into: &residual) {
                continue
            }

            switch current {
            case .ident("method"), .keyword("method"):
                advance()
                try expect(.equals)

                let rawMethod: String
                switch current {
                case let .ident(value), let .keyword(value):
                    rawMethod = value
                default:
                    throw ParserError.unexpectedToken(
                        current,
                        expected: "straight_line, the only method that is calculated",
                        at: loc()
                    )
                }

                // The other methods have no projection yet; accepting one would mean no depreciation at all.
                guard let parsed = DepreciationMethod(rawValue: rawMethod),
                      parsed.canonical == .straight_line else {
                    throw ParserError.unexpectedToken(
                        current,
                        expected: "straight_line, the only method that is calculated",
                        at: loc()
                    )
                }

                method = parsed.canonical
                advance()

            case .ident("useful_life_years"), .keyword("useful_life_years"),
                 .ident("useful_life"), .keyword("useful_life"):
                advance()
                try expect(.equals)

                guard case let .number(n) = current else {
                    throw ParserError.unexpectedToken(
                        current,
                        expected: "number",
                        at: loc()
                    )
                }

                usefulLifeYears = n
                advance()

            case .ident("account"), .keyword("account"):
                advance()
                try expect(.equals)
                accountRef = try parseAccountRefFlexible()

            case .ident("contra"), .keyword("contra"),
                 .ident("contra_account"), .keyword("contra_account"):
                advance()
                try expect(.equals)
                contraRef = try parseAccountRefFlexible()

            default:
                throw ParserError.unexpectedToken(
                    current,
                    expected: "method / useful_life (in years) / residual_value / account / contra / rollforward",
                    at: loc()
                )
            }
        }

        try expect(.rBrace)

        guard let method else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation.method",
                at: loc()
            )
        }

        guard let usefulLifeYears else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation.useful_life",
                at: loc()
            )
        }

        guard let accountRef else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation.account",
                at: loc()
            )
        }

        guard let contraRef else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation.contra",
                at: loc()
            )
        }

        return DepreciationConfigDraft(
            residual: residual,
            accountRef: accountRef,
            contraRef: contraRef,
            method: method,
            usefulLifeYears: usefulLifeYears
        )
    }
}
