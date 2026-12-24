import Accounting
import Foundation
import GrammarParsing
import Position
import Primitives

/// Reads `transactions/**.ec` with `ECGrammar.transactions()`. Dates are in the zone of the books.
public struct ECTransactionsReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.transactions())
    }

    public let timeZone: TimeZone

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> [Transaction] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        return try root.all("transaction").map { try transaction($0, in: syntax) }
    }

    private func transaction(_ node: Node, in syntax: ECSyntax) throws -> Transaction {
        var id: Int?
        var date: DateSpecification?
        var source: TransactionSource?
        var identifiers = TransactionIdentifiers()
        var amount: TransactionAmount?
        var details: String?
        var counterparty: TransactionCounterparty?
        var metadata: [String: String] = [:]
        var status: TransactionStatus?

        func text(_ value: Node) -> String {
            value.name == "quoted" ? ECValues.unquoted(value.text ?? "") : value.text ?? ""
        }

        for item in node.children {
            switch item.field ?? item.name {
            case "id":
                id = try ECValues.integer(item, in: syntax)
            case "source":
                let raw = text(item)
                guard let parsed = (try? TransactionSource.parse(from: raw)) ?? (try? TransactionSource.parse(from: raw.lowercased())) else {
                    throw syntax.fail("Expected \(TransactionSource.allCases.map(\.rawValue).joined(separator: "|")), but found '\(raw)'.", at: item)
                }
                source = parsed
            case "status":
                guard let parsed = try? TransactionStatus.parse(from: text(item)) else {
                    throw syntax.fail("Expected pending|cleared|reconciled|voided, but found '\(text(item))'.", at: item)
                }
                status = parsed
            case "date_field":
                date = try ECValues.dateSpecification(item, timeZone: timeZone, in: syntax)
            case "identifiers":
                identifiers = TransactionIdentifiers()
                for (key, value) in item.settings {
                    let number = try integer(value, in: syntax)
                    if key == "platform_account_id" {
                        identifiers.platformAccountID = number
                    } else {
                        identifiers.platformTransactionID = number
                    }
                }
            case "amount":
                amount = try self.amount(item, in: syntax)
            case "free_text":
                let (keyword, body) = ECValues.freeText(item)
                guard keyword == "details" else {
                    throw syntax.fail("Expected id/date/source/identifiers/amount/details/counterparty/metadata/status, but found '\(keyword)'.", at: item)
                }
                details = body
            case "counterparty":
                counterparty = try self.counterparty(item, in: syntax)
            case "metadata":
                metadata = try ECMetadata.read(item, in: syntax)
            default:
                continue
            }
        }

        guard let id, let date, let source, let amount else {
            throw syntax.fail("A transaction needs an id, a date, a source and an amount { … }.", at: node)
        }

        return Transaction(
            id: id,
            date: date,
            source: source,
            identifiers: identifiers,
            amount: amount,
            details: details,
            counterparty: counterparty,
            metadata: metadata,
            status: status ?? .pending
        )
    }

    /// A whole number, also when written as a word or in quotes, as before.
    private func integer(_ value: Node, in syntax: ECSyntax) throws -> Int {
        if value.name == "number" { return try ECValues.integer(value, in: syntax) }
        let raw = value.name == "quoted" ? ECValues.unquoted(value.text ?? "") : value.text ?? ""
        guard let number = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw syntax.fail("Expected a whole number, but found '\(raw)'.", at: value)
        }
        return number
    }

    private func amount(_ node: Node, in syntax: ECSyntax) throws -> TransactionAmount {
        var currency: String?
        var gross: Money?
        var fee: Money?
        var net: Money?

        for (key, value) in node.settings {
            switch key {
            case "currency":
                guard value.name != "number" else { throw syntax.fail("Expected a currency such as EUR.", at: value) }
                currency = value.name == "quoted" ? ECValues.unquoted(value.text ?? "") : value.text
            case "gross": gross = try ECValues.money(value, in: syntax)
            case "fee": fee = try ECValues.money(value, in: syntax)
            default: net = try ECValues.money(value, in: syntax)
            }
        }

        guard let currency, let gross else { throw syntax.fail("An amount needs a currency and gross.", at: node) }
        do throws(TransactionAmount.Error) {
            return try TransactionAmount(.init(currency: currency, gross: gross, fee: fee, net: net))
        } catch {
            throw syntax.fail(error.errorDescription ?? "\(error)", at: node)
        }
    }

    private func counterparty(_ node: Node, in syntax: ECSyntax) throws -> TransactionCounterparty {
        var counterparty = TransactionCounterparty()
        for (key, value) in try ECMetadata.read(node, in: syntax) {
            switch key {
            case "name": counterparty.name = value
            case "iban": counterparty.iban = value
            case "bic": counterparty.bic = value
            default: throw syntax.fail("Expected name/iban/bic, but found '\(key)'.", at: node)
            }
        }
        return counterparty
    }
}
