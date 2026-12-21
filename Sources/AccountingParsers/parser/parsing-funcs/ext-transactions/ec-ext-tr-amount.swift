import Foundation
import Accounting
import Position

public extension EntryCompilerParsing {
    @inlinable
    func parseTransactionAmountBlock() throws -> TransactionAmount {
        let place = loc()
        try expect(.keyword("amount"))
        try beginBlock()

        var currency: String?
        var gross: Money?
        var fee: Money?
        var net: Money?

        while current != .rBrace && current != .eof {
            switch current {
            case .ident("currency"), .keyword("currency"):
                try expectFieldEquals("currency")
                switch current {
                case let .ident(s), let .keyword(s), let .string(s): currency = s; advance()
                    default: 
                        throw ParserError.unexpectedToken(current, expected: "identifier|string", at: loc())
                }

            case .ident("gross"), .keyword("gross"):
                try expectFieldEquals("gross")
                gross = try expectMoney()

            case .ident("fee"), .keyword("fee"):
                try expectFieldEquals("fee")
                fee = try expectMoney()

            case .ident("net"), .keyword("net"):
                try expectFieldEquals("net")
                net = try expectMoney()

            default:
                throw ParserError.unexpectedToken(current, expected: "currency/gross[/fee][/net]", at: loc())
            }
        }

        try endBlock()
        guard let c = currency, let g = gross else {
            throw ParserError.unexpectedToken(current, expected: "currency and gross", at: loc())
        }

        do throws(TransactionAmount.Error) {
            return try TransactionAmount(.init(currency: c, gross: g, fee: fee, net: net))
        } catch {
            throw ParserError.invalid(error.errorDescription ?? "\(error)", at: place)
        }
    }
}
