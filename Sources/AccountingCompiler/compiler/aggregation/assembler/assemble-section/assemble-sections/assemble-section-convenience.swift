import Accounting
import Foundation

public extension RGSAssembler {
    static func summarizeBalanceSides(
        chart: CompiledChart,
        bundle: StatementBundle,
        bounds: AlphaBounds = .default
    ) throws -> BalanceAlphaSections {
        let maps = try RGSAssembler.makeMaps(from: chart)
        return try RGSAssembler.balanceAlphaSections(
            totals: bundle.totalsById,
            maps: maps,
            bounds: bounds
        )
    }
}
