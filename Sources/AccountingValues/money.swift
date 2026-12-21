import Foundation
import Primitives

/// An amount in euros with at most two decimals. It can be negative.
///
/// Amounts that are read or booked are `Money`. A sum or a share of them is a plain `Decimal`,
/// which `Money.round` brings back to cents.
public struct Money: CodableInvariant, Hashable, Comparable, Sendable {
    public typealias Raw = Decimal

    public enum Error: Swift.Error, Equatable, Sendable {
        case notANumber
        case fractionOfACent(Decimal)
    }

    public static let scale = 2
    public static let zero: Money = 0

    public let value: Decimal

    public var raw: Decimal {
        value
    }

    public init(_ raw: Decimal) throws(Error) {
        guard raw.isFinite else {
            throw .notANumber
        }

        guard Self.round(raw) == raw else {
            throw .fractionOfACent(raw)
        }

        self.value = raw
    }

    public static func < (lhs: Money, rhs: Money) -> Bool {
        lhs.value < rhs.value
    }

    /// To whole cents, half a cent away from zero.
    public static func round(
        _ value: Decimal
    ) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }

    // Through a single value container: coders write a `Decimal` as a number only that way.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()

        do {
            try self.init(container.decode(Decimal.self))
        } catch let error as Error {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid amount: \(error)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

extension Money: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int) {
        self.value = Decimal(value)
    }
}

extension Money: CustomStringConvertible {
    public var description: String {
        "\(value)"
    }
}
