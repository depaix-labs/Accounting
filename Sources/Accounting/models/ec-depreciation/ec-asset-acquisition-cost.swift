import Foundation

public struct AssetAcquisitionCost: Sendable, Codable {
    public let direct: Money
    public let indirect: Money

    public init(
        direct: Money,
        indirect: Money = .zero
    ) {
        self.direct = direct
        self.indirect = indirect
    }

    public var cost: Decimal {
        direct.value + indirect.value
    }
}
