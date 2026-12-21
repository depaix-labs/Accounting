import Foundation
import Primitives

/// How long an asset is used, in years. Part of a month counts as a whole one.
public struct UsefulLife: DecimalInvariant, Hashable, Sendable {
    public typealias Raw = Decimal

    public enum Error: Swift.Error, Equatable, Sendable {
        case notPositive(Decimal)
    }

    public let years: Decimal

    public var raw: Decimal {
        years
    }

    public var months: Int {
        Int((years * 12 as NSDecimalNumber).doubleValue.rounded(.up))
    }

    public init(_ raw: Decimal) throws(Error) {
        guard raw.isFinite, raw > 0 else {
            throw .notPositive(raw)
        }

        self.years = raw
    }
}

/// What an asset is still worth at the end of its life.
public enum DepreciationResidual: Sendable, Codable, Hashable {
    /// Of the acquisition cost.
    case percentage(Percentage)
    case amount(Money)

    public func amount(
        of cost: Decimal
    ) -> Decimal {
        switch self {
        case .percentage(let percentage):
            Money.round(cost * percentage.fraction)
        case .amount(let amount):
            amount.value
        }
    }

    /// In percent of the cost.
    public func percentage(
        of cost: Decimal
    ) -> Decimal {
        switch self {
        case .percentage(let percentage):
            percentage.percent
        case .amount(let amount):
            cost == 0 ? 0 : amount.value / cost * 100
        }
    }
}

/// The `depreciation` block of an asset, as written. It is straight-line, the only method that is
/// calculated. The cost and the first day are in the asset's `profile`; `DepreciationConfig` has all.
public struct DepreciationDeclaration: Sendable, Codable, Hashable {
    public let life: UsefulLife
    public let residual: DepreciationResidual
    public let account: AccountRef
    public let contra: AccountRef

    public init(
        life: UsefulLife,
        residual: DepreciationResidual,
        account: AccountRef,
        contra: AccountRef
    ) {
        self.life = life
        self.residual = residual
        self.account = account
        self.contra = contra
    }
}
