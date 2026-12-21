import Foundation

/// What an asset is still worth at the end of its life, as declared.
public enum DepreciationResidual: Sendable, Codable, Hashable {
    /// Of the acquisition cost.
    case percentage(Percentage)
    case amount(Money)
}

public struct DepreciationResidualValue: Sendable, Codable {
    public let declared: DepreciationResidual
    private let acquisitionCost: AssetAcquisitionCost

    public init(
        _ declared: DepreciationResidual,
        acquisitionCost: AssetAcquisitionCost
    ) {
        self.declared = declared
        self.acquisitionCost = acquisitionCost
    }

    public var percentage: Decimal {
        switch declared {
        case .percentage(let value):
            return value.percent
        case .amount(let value):
            return acquisitionCost.cost == 0 ? 0 : value.value / acquisitionCost.cost * 100
        }
    }

    public var amount: Decimal {
        switch declared {
        case .percentage(let value):
            return Money.round(acquisitionCost.cost * value.fraction)
        case .amount(let value):
            return value.value
        }
    }
}
