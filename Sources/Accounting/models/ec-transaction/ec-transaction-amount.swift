import Foundation
import Primitives

/// What was paid, what the platform kept, and what arrived: net = gross - fee.
public struct TransactionAmount: CodableInvariant, Sendable {
    public struct Raw: Codable, Sendable {
        public var currency: String
        public var gross: Money
        public var fee: Money?
        public var net: Money?

        public init(
            currency: String,
            gross: Money,
            fee: Money? = nil,
            net: Money? = nil
        ) {
            self.currency = currency
            self.gross = gross
            self.fee = fee
            self.net = net
        }
    }

    public enum Error: LocalizedError, Equatable, Sendable {
        case invalidCurrency(String)
        case netDiffers(net: Money, expected: Decimal)

        public var errorDescription: String? {
            switch self {
            case .invalidCurrency(let currency):
                "'\(currency)' isn't a currency code such as EUR."
            case .netDiffers(let net, let expected):
                "The net amount is \(net), but gross minus fee is \(expected)."
            }
        }
    }

    public let currency: String
    public let gross: Money
    public let fee: Money?
    /// As declared; nil when only gross and fee are.
    public let net: Money?

    public var raw: Raw {
        .init(currency: currency, gross: gross, fee: fee, net: net)
    }

    public init(_ raw: Raw) throws(Error) {
        guard raw.currency.count == 3,
              raw.currency.allSatisfy({ $0.isASCII && $0.isUppercase }) else {
            throw .invalidCurrency(raw.currency)
        }

        let expected = raw.gross.value - (raw.fee ?? .zero).value

        if let net = raw.net, net.value != expected {
            throw .netDiffers(net: net, expected: expected)
        }

        self.currency = raw.currency
        self.gross = raw.gross
        self.fee = raw.fee
        self.net = raw.net
    }
}
