import Foundation
import Primitives

/// How the investment in an asset is divided over the owners for the KIA, as declared:
///
///     kia { shares { percentage { levi = 60 casper = 40 } } }
///     kia { shares { amount { levi = 1200.00 casper = 800.00 } } }
public struct KIAShares: CodableInvariant, Hashable, Sendable {
    public struct Part<Value: Codable & Hashable & Sendable>: Codable, Hashable, Sendable {
        public let owner: EntityRef
        public let value: Value

        public init(
            owner: EntityRef,
            value: Value
        ) {
            self.owner = owner
            self.value = value
        }
    }

    public enum Raw: Codable, Hashable, Sendable {
        case percentages([Part<Percentage>])
        case amounts([Part<Money>])
    }

    public enum Error: LocalizedError, Equatable, Sendable {
        case empty
        case percentagesNotWhole(Decimal)

        public var errorDescription: String? {
            switch self {
            case .empty:
                "The KIA shares are empty."
            case .percentagesNotWhole(let total):
                "The KIA shares add up to \(total)%, not 100%."
            }
        }
    }

    /// Room for three times 33.33%, or a cent.
    private static let tolerance = Decimal(1) / 100

    public let raw: Raw

    public init(_ raw: Raw) throws(Error) {
        switch raw {
        case .percentages(let parts):
            guard !parts.isEmpty else {
                throw .empty
            }

            let total = parts.map(\.value).total
            guard (total - 100).magnitude <= Self.tolerance else {
                throw .percentagesNotWhole(total)
            }

        case .amounts(let parts):
            guard !parts.isEmpty else {
                throw .empty
            }
        }

        self.raw = raw
    }

    /// The part of `cost` for each owner.
    public func divide(
        _ cost: Decimal
    ) throws(KIADivisionError) -> [KIAOwnerShare] {
        guard cost > 0 else {
            throw .noCost(cost)
        }

        switch raw {
        case .percentages(let parts):
            return parts.map {
                KIAOwnerShare(
                    owner: $0.owner,
                    percentage: $0.value.percent,
                    amount: cost * $0.value.fraction
                )
            }

        case .amounts(let parts):
            let total = parts.reduce(Decimal(0)) { $0 + $1.value.value }
            guard (total - cost).magnitude <= Self.tolerance else {
                throw .amountsDiffer(total: total, cost: cost)
            }

            return parts.map {
                KIAOwnerShare(
                    owner: $0.owner,
                    percentage: $0.value.value / cost * 100,
                    amount: $0.value.value
                )
            }
        }
    }
}

public enum KIADivisionError: LocalizedError, Equatable, Sendable {
    case noCost(Decimal)
    case amountsDiffer(total: Decimal, cost: Decimal)

    public var errorDescription: String? {
        switch self {
        case .noCost(let cost):
            "KIA shares need a positive acquisition cost, not \(cost)."
        case .amountsDiffer(let total, let cost):
            "The KIA amounts add up to \(total), but the asset cost \(cost)."
        }
    }
}

/// What one owner invested in an asset. The percentage is what it comes down to, so it can carry
/// rounding.
public struct KIAOwnerShare: Sendable, Hashable {
    public let owner: EntityRef
    public let percentage: Decimal
    public let amount: Decimal
}
