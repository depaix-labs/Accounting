import Foundation
import Accounting

public extension EntryCompilerParsing {
    /// residual_value = 300                  an amount
    /// residual_value { percentage = 20 }    a percentage of the cost; also residual_percent = 20
    /// residual_value { amount = 300 }
    @inlinable
    func parseResidualValue(
        into residual: inout DepreciationResidual
    ) throws -> Bool {
        let percentNames = ["residual_percent", "residual_percentage"]
        let isPercent = matchNameToken(percentNames) != nil
        guard isPercent || matchNameToken(["residual_value", "residual", "salvage_value"]) != nil else {
            return false
        }
        advance()

        if current == .equals {
            advance()
            residual = isPercent ? .percentage(try expectPercentage()) : .amount(try expectMoney())
        } else {
            try expect(.lBrace)
            var found: DepreciationResidual?

            while current != .rBrace && current != .eof {
                switch current {
                case .ident("percent"), .keyword("percent"),
                     .ident("percentage"), .keyword("percentage"):
                    guard found == nil else {
                        throw ParserError.unexpectedToken(current, expected: "one percentage or amount", at: loc())
                    }
                    advance(); try expect(.equals)
                    found = .percentage(try expectPercentage())

                case .ident("amount"), .keyword("amount"),
                     .ident("value"), .keyword("value"):
                    guard found == nil else {
                        throw ParserError.unexpectedToken(current, expected: "one percentage or amount", at: loc())
                    }
                    advance(); try expect(.equals)
                    found = .amount(try expectMoney())

                default:
                    throw ParserError.unexpectedToken(current, expected: "percentage or amount", at: loc())
                }
            }
            try expect(.rBrace)

            guard let found else {
                throw ParserError.unexpectedToken(current, expected: "percentage or amount in residual_value", at: loc())
            }
            residual = found
        }

        return true
    }
}
