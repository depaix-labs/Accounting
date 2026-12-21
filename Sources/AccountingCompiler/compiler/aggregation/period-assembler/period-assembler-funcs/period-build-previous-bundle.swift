import Accounting
import Foundation

extension PeriodAssembler {
    @inline(__always)
    public static func buildPreviousBundle(
        chart: CompiledChart,
        wins: PeriodWindows,
        anchor: Date,
        result: EntryCompileDriver.Result,
        cut: AssembleCut,
        omslag: OmslagMode,
        entity: BusinessEntity,
        shape: PeriodShape,
        calendar: Calendar
    ) throws -> (range: PeriodWindow, bundle: StatementBundle)? {
        guard let p = wins.previous else {
            return nil
        }

        let prevWin = p
        let histPrev = PeriodWindow(
            from: nil,
            to: p.from.map { d in
                let previousDay = calendar.date(
                    byAdding: .day,
                    value: -1,
                    to: d
                )!

                return calendar.dayEnd(previousDay)
            },
            timeZone: calendar.timeZone
        )

        var ePrevWin: [LinkedEntry] = []
        var ePrevHist: [LinkedEntry] = []

        ePrevWin.reserveCapacity(result.linked.count)
        ePrevHist.reserveCapacity(result.linked.count)

        for re in result.linked {
            let d = re.date

            if within(d, window: prevWin) {
                ePrevWin.append(re)
            }

            if within(d, window: histPrev) {
                ePrevHist.append(re)
            }
        }

        let idIndex = result.entities.idIndex

        let tbPrevWin = trialBalance(
            ePrevWin,
            entityId: { idIndex[$0] }
        )
        let tbPrevHist = trialBalance(
            ePrevHist,
            entityId: { idIndex[$0] }
        )

        let slicesPrev = result.entities.ownershipSlices(
            asOf: p.to ?? anchor
        )

        let bundle = try assembleSplitSeeds(
            chart: chart,
            tbIncomeWindow: tbPrevWin,
            tbBalanceWindow: tbPrevWin,
            tbOverlayForNI: tbPrevWin,
            tbPreWindowForOpening: tbPrevHist,
            cut: cut,
            omslag: omslag,
            entity: entity,
            ownershipSlices: slicesPrev,
            entityIdOnRow: { $0.entityId }
        )

        return (
            p,
            attachFinancialAverages(
                bundle,
                shape: shape,
                range: p,
                calendar: calendar
            )
        )
    }
}
