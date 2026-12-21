import Foundation

public enum InventoryAdjustmentDirection: String, Codable, Sendable, Equatable, Hashable {
    case addition, add
    case reduction, remove
    // case none
}

public struct InventoryAdjustment: Codable, Sendable, Equatable, Hashable {
    public let mutation: InventoryAdjustmentDirection
    public let count: Double

    public init(
        mutation: InventoryAdjustmentDirection,
        count: Double
    ) {
        self.mutation = mutation
        self.count = count
    }
}
