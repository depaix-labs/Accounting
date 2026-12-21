import Foundation

/// What an asset is still worth at the end of its life, as declared.
public enum DepreciationResidual: Sendable, Codable, Hashable {
    /// Percentage points of the cost: 20 is 20%, 1 is 1%.
    case percentage(Decimal)
    case amount(Decimal)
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
            return value
        case .amount(let value):
            return acquisitionCost.cost == 0 ? 0 : value / acquisitionCost.cost * 100
        }
    }

    public var amount: Decimal {
        switch declared {
        case .percentage(let value):
            return AccountingMoney.round(max(0, acquisitionCost.cost * value / 100))
        case .amount(let value):
            return AccountingMoney.round(max(0, value))
        }
    }
}
