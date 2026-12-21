import Accounting
import Foundation

public enum KIAProjection {
    public static func run(
        entities: EntityStore,
        request: KIAProjectionRequest,
        calendar: Calendar
    ) -> KIAProjectionResult {
        let assessed = KIAAssetAssessor.assess(
            entities: entities,
            taxYear: request.period.taxYear,
            config: request.config,
            calendar: calendar
        )

        let total = assessed.qualified.reduce(Decimal(0)) { partial, asset in
            partial + asset.qualifyingAmount
        }

        let deduction = KIACalculator.compute(
            qualifyingInvestmentTotal: total,
            config: request.config
        )

        return KIAProjectionResult(
            taxYear: request.period.taxYear,
            timeZone: calendar.timeZone,
            qualifyingInvestmentTotal: total,
            deduction: deduction,
            qualifiedAssets: assessed.qualified,
            excludedAssets: assessed.excluded,
            diagnostics: assessed.diagnostics
        )
    }
}
