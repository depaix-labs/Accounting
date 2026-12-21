import Foundation
import Primitives

/// A part of a whole, 0% to 100%. `Percentage(60)` is 60%, and `Percentage(1)` is 1%.
///
/// To take that part of an amount, multiply by `fraction`. There is no conversion that guesses
/// whether a bare number was meant as 60 or as 0.6.
public struct Percentage: CodableInvariant, Hashable, Comparable, Sendable {
    public typealias Raw = Decimal

    public enum Error: Swift.Error, Equatable, Sendable {
        case outOfRange(Decimal)
    }

    public static let zero = Percentage(unchecked: 0)
    public static let whole = Percentage(unchecked: 100)

    /// 0...100
    public let percent: Decimal

    /// 0...1
    public var fraction: Decimal {
        percent / 100
    }

    public var raw: Decimal {
        percent
    }

    public init(_ raw: Decimal) throws(Error) {
        guard raw.isFinite, raw >= 0, raw <= 100 else {
            throw .outOfRange(raw)
        }

        self.percent = raw
    }

    public init(fraction: Decimal) throws(Error) {
        try self.init(fraction * 100)
    }

    private init(unchecked percent: Decimal) {
        self.percent = percent
    }

    public static func < (lhs: Percentage, rhs: Percentage) -> Bool {
        lhs.percent < rhs.percent
    }

    // Through a single value container: coders write a `Decimal` as a number only that way.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()

        do {
            try self.init(container.decode(Decimal.self))
        } catch let error as Error {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid percentage: \(error)")
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(percent)
    }
}

extension Percentage: CustomStringConvertible {
    public var description: String {
        "\(percent)%"
    }
}

public extension Sequence where Element == Percentage {
    /// In percent. A plain number, because a sum can pass 100.
    var total: Decimal {
        reduce(0) { $0 + $1.percent }
    }
}
