import Accounting
import Foundation

public struct ProfitAllocation: Sendable {
    public let niTotal: Decimal
    public let usePosted: Bool
    public let usedAmounts: [Int: Decimal]        // per owner
    public let effectiveShares: [Int: Decimal]  // 0…1
    public let source: WinstSource
    public init(niTotal: Decimal, usePosted: Bool, usedAmounts: [Int: Decimal], effectiveShares: [Int: Decimal], source: WinstSource) {
        self.niTotal = niTotal; self.usePosted = usePosted; self.usedAmounts = usedAmounts; self.effectiveShares = effectiveShares; self.source = source
    }
}

