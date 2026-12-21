import Foundation
import Accounting
import Position

public extension EntryCompilerParsing {
    @inlinable
    func parseDepreciationBlock() throws -> DepreciationDeclaration {
        guard current == .keyword("depreciation") || current == .ident("depreciation") else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation",
                at: loc()
            )
        }

        advance()
        try expect(.lBrace)

        var hasMethod = false
        var life: UsefulLife?
        var residual: DepreciationResidual = .percentage(.zero)
        var accountRef: AccountRef?
        var contraRef: AccountRef?

        while current != .rBrace && current != .eof {
            if try parseResidualValue(into: &residual) {
                continue
            }

            switch current {
            case .ident("method"), .keyword("method"):
                advance()
                try expect(.equals)

                // The other methods have no projection yet; accepting one would mean no depreciation at all.
                switch current {
                case .ident("straight_line"), .keyword("straight_line"), .ident("sl"), .keyword("sl"):
                    hasMethod = true
                    advance()

                default:
                    throw ParserError.unexpectedToken(
                        current,
                        expected: "straight_line, the only method that is calculated",
                        at: loc()
                    )
                }

            case .ident("rollforward"), .keyword("rollforward"):
                // Accepting it would mean depreciating as if nothing had changed.
                throw ParserError.invalid(
                    "A later investment or revision of an asset (rollforward) isn't calculated yet.",
                    at: loc()
                )

            case .ident("useful_life_years"), .keyword("useful_life_years"),
                 .ident("useful_life"), .keyword("useful_life"):
                advance()
                try expect(.equals)

                let place = loc()
                let years = try expectDecimal()

                do {
                    life = try UsefulLife(years)
                } catch {
                    throw ParserError.invalid("A useful life of \(years) years isn't possible.", at: place)
                }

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
                    expected: "method / useful_life (in years) / residual_value / account / contra",
                    at: loc()
                )
            }
        }

        try expect(.rBrace)

        guard hasMethod else {
            throw ParserError.unexpectedToken(
                current,
                expected: "depreciation.method",
                at: loc()
            )
        }

        guard let life else {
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

        return DepreciationDeclaration(
            life: life,
            residual: residual,
            account: accountRef,
            contra: contraRef
        )
    }
}
