import Accounting
import Foundation

public enum PeriodValidatedAssemblyError: Error, Equatable, Sendable {
    case missingPreviousSourceSelection
}

/// Compiled books with their chart and validated postings, built once and
/// shared by every period that is assembled from them.
public struct PeriodSource: Sendable {
    public let result: EntryCompileDriver.Result
    public let chart: CompiledChart
    let postingIndex: RGSPeriodPostingIndex

    public init(
        _ result: EntryCompileDriver.Result
    ) throws {
        let entityIDs = result.entities.idIndex

        self.result = result
        self.chart = try PeriodAssembler.buildChart(from: result)
        self.postingIndex = try RGSPeriodPostingIndex(
            chart: chart,
            entries: result.resolved,
            entityId: { entityIDs[$0] }
        )
    }
}

extension PeriodAssembler {
    struct PreparedValidatedPeriod: Sendable {
        let chart: CompiledChart
        let windows: PeriodWindows
        let sources: RGSPeriodResolvedSeedProjection
    }

    /// Build one authoritative posting index and derive every reporting view
    /// from the original resolved-entry collection.
    static func prepareValidatedPeriod(
        shape: PeriodShape,
        anchor: Date,
        result: EntryCompileDriver.Result,
        calendar: Calendar
    ) throws -> PreparedValidatedPeriod {
        let windows = resolveWindows(
            shape: shape,
            anchor: anchor,
            calendar: calendar
        )
        return try prepareValidatedPeriod(
            windows: windows,
            result: result,
            calendar: calendar
        )
    }

    /// Preserve authoritative caller-supplied windows rather than
    /// reconstructing them from a shape and anchor.
    static func prepareValidatedPeriod(
        windows: PeriodWindows,
        result: EntryCompileDriver.Result,
        calendar: Calendar
    ) throws -> PreparedValidatedPeriod {
        try prepareValidatedPeriod(
            windows: windows,
            source: PeriodSource(result),
            calendar: calendar
        )
    }

    static func prepareValidatedPeriod(
        windows: PeriodWindows,
        source: PeriodSource,
        calendar: Calendar
    ) throws -> PreparedValidatedPeriod {
        let selection = PeriodEntrySelection(
            sourceEntries: source.result.resolved,
            windows: windows,
            calendar: calendar
        )

        return PreparedValidatedPeriod(
            chart: source.chart,
            windows: windows,
            sources: try source.postingIndex.project(selection)
        )
    }

    /// Current-period presentation from validated source movements.
    static func buildValidatedCurrentBundle(
        prepared: PreparedValidatedPeriod,
        anchor: Date,
        result: EntryCompileDriver.Result,
        cut: AssembleCut,
        omslag: OmslagMode,
        entity: BusinessEntity,
        shape: PeriodShape,
        calendar: Calendar
    ) throws -> StatementBundle {
        let ownership = result.entities.ownershipSlices(
            asOf: prepared.windows.window.to ?? anchor
        )

        let bundle = try assembleSplitResolvedSeeds(
            chart: prepared.chart,
            incomeWindow: prepared.sources.window,
            balanceWindow: prepared.sources.window,
            overlayForNI: prepared.sources.window,
            preWindowForOpening: prepared.sources.historical,
            cut: cut,
            omslag: omslag,
            entity: entity,
            ownershipSlices: ownership
        )

        return attachFinancialAverages(
            bundle,
            shape: shape,
            range: prepared.windows.window,
            calendar: calendar
        )
    }

    /// Previous-period presentation uses its own historical opening and
    /// ownership cutoff, but references the same original source postings.
    static func buildValidatedPreviousBundle(
        prepared: PreparedValidatedPeriod,
        anchor: Date,
        result: EntryCompileDriver.Result,
        cut: AssembleCut,
        omslag: OmslagMode,
        entity: BusinessEntity,
        shape: PeriodShape,
        calendar: Calendar
    ) throws -> PeriodAssembleResultPeriod? {
        guard let previousWindow = prepared.windows.previous else {
            return nil
        }

        guard let previous = prepared.sources.previous,
              let historical = prepared.sources.previousHistorical else {
            throw PeriodValidatedAssemblyError.missingPreviousSourceSelection
        }

        let ownership = result.entities.ownershipSlices(
            asOf: previousWindow.to ?? anchor
        )

        let bundle = try assembleSplitResolvedSeeds(
            chart: prepared.chart,
            incomeWindow: previous,
            balanceWindow: previous,
            overlayForNI: previous,
            preWindowForOpening: historical,
            cut: cut,
            omslag: omslag,
            entity: entity,
            ownershipSlices: ownership
        )

        return PeriodAssembleResultPeriod(
            range: previousWindow,
            bundle: attachFinancialAverages(
                bundle,
                shape: shape,
                range: previousWindow,
                calendar: calendar
            )
        )
    }
}
