import Accounting
import Foundation

extension EquityRollforward {
    public static func history(
        title: String = "Equity rollforward (backsolved)",
        allPeriods: [EquityPeriod],
        chart: CompiledChart,
        entities: EntityStore,
        view: ClosedRange<Int>?,
        config cfg: EquityRollforwardConfig = .init(),
        afterEachPeriod: ((EquityPeriod, [Int], [Int: OwnerDelta], EquityRollforwardConfig) -> Void)? = nil
    ) throws {
        let report = try Self.report(
            title: title,
            allPeriods: allPeriods,
            chart: chart,
            entities: entities,
            view: view,
            config: cfg
        )

        printHeader(report.title)

        guard !report.periods.isEmpty else {
            print("(no periods)")
            return
        }

        for msg in report.anchorMessages {
            print(msg)
        }

        Self.printDiagnostics(report.diagnostics, entities: entities)

        let renderedPeriods: [EquityPeriod]
        if let viewRange = view {
            let clampedLower = max(viewRange.lowerBound, allPeriods.startIndex)
            let clampedUpper = min(viewRange.upperBound, allPeriods.endIndex - 1)
            renderedPeriods = Array(allPeriods[clampedLower...clampedUpper])
        } else {
            renderedPeriods = allPeriods
        }

        for (period, rendered) in zip(renderedPeriods, report.periods) {
            printPeriod(
                label: rendered.label,
                rows: rendered.rows,
                entities: entities,
                cfg: cfg
            )

            afterEachPeriod?(
                period,
                rendered.rows.owners,
                rendered.rows.deltas,
                cfg
            )
        }
    }

    public static func history_async(
        title: String = "Equity rollforward (backsolved)",
        allPeriods: [EquityPeriod],
        chart: CompiledChart,
        entities: EntityStore,
        view: ClosedRange<Int>?,
        config cfg: EquityRollforwardConfig = .init(),
        afterEachPeriod: ((EquityPeriod, [Int], [Int: OwnerDelta], EquityRollforwardConfig) -> Void)? = nil
    ) async throws {
        let report = try await report_async(
            title: title,
            allPeriods: allPeriods,
            chart: chart,
            entities: entities,
            view: view,
            config: cfg
        )

        printHeader(report.title)

        guard !report.periods.isEmpty else {
            print("(no periods)")
            return
        }

        for msg in report.anchorMessages {
            print(msg)
        }

        Self.printDiagnostics(report.diagnostics, entities: entities)

        let renderedPeriods: [EquityPeriod]
        if let viewRange = view {
            let clampedLower = max(viewRange.lowerBound, allPeriods.startIndex)
            let clampedUpper = min(viewRange.upperBound, allPeriods.endIndex - 1)
            renderedPeriods = Array(allPeriods[clampedLower...clampedUpper])
        } else {
            renderedPeriods = allPeriods
        }

        for (period, rendered) in zip(renderedPeriods, report.periods) {
            printPeriod(
                label: rendered.label,
                rows: rendered.rows,
                entities: entities,
                cfg: cfg
            )

            afterEachPeriod?(
                period,
                rendered.rows.owners,
                rendered.rows.deltas,
                cfg
            )
        }
    }
}

public enum EquityHistoryError: LocalizedError, Equatable {
    case customRange
    /// The statements weren't assembled from dated entries, so their profit can't be divided.
    case undatedBundle
    case noEntries

    public var errorDescription: String? {
        switch self {
        case .customRange:
            "Equity is solved period by period from the first entry, so it can't cover a custom range. Use year, half, quarter, month or week with --anchor."
        case .noEntries:
            "There are no entries, so there is no equity to follow."

        case .undatedBundle:
            "Equity needs statements that were assembled from dated entries."
        }
    }
}

extension EquityRollforward {
    private struct Slice: Sendable {
        let label: String
        let window: PeriodWindow
        let asOf: Date
    }

    /// Every period from the first entry through `endAsOf`; the last one stops there.
    private static func slices(
        entries: [Entry],
        endAsOf: Date,
        kind: PeriodKind,
        calendar: Calendar,
        settings: EntryCompilerSettings
    ) throws -> [Slice] {
        switch kind {
        case .lifetime:
            return [
                Slice(
                    label: "lifetime",
                    window: PeriodWindow(from: nil, to: nil, timeZone: calendar.timeZone),
                    asOf: endAsOf
                ),
            ]

        case .custom:
            throw EquityHistoryError.customRange

        case .year, .half, .quarter, .month, .week:
            break
        }

        guard let first = try entries.map({ try $0.postingDate(using: settings) }).min() else {
            throw EquityHistoryError.noEntries
        }

        var start = periodStart(
            for: first,
            kind: kind,
            calendar: calendar
        )
        var slices: [Slice] = []

        while start <= endAsOf {
            let next = nextPeriodStart(
                after: start,
                kind: kind,
                calendar: calendar
            )
            let end = min(
                next.addingTimeInterval(-1),
                endAsOf
            )

            slices.append(
                Slice(
                    label: labelForPeriodStart(start, kind: kind, calendar: calendar),
                    window: PeriodWindow(from: start, to: end, timeZone: calendar.timeZone),
                    asOf: end
                )
            )
            start = next
        }

        return slices
    }

    public static func history_from_inception(
        entries: [Entry],
        endAsOf: Date,
        kind: PeriodKind,
        calendar: Calendar,
        settings: EntryCompilerSettings,
        assemble: (PeriodWindow) throws -> StatementBundle
    ) throws -> [EquityPeriod] {
        try slices(
            entries: entries,
            endAsOf: endAsOf,
            kind: kind,
            calendar: calendar,
            settings: settings
        ).map {
            EquityPeriod(
                label: $0.label,
                bundle: try assemble($0.window),
                asOf: $0.asOf
            )
        }
    }

    /// The same periods, assembled concurrently.
    public static func history_from_inception_async(
        entries: [Entry],
        endAsOf: Date,
        kind: PeriodKind,
        calendar: Calendar,
        settings: EntryCompilerSettings,
        assemble: @escaping @Sendable (PeriodWindow) throws -> StatementBundle
    ) async throws -> [EquityPeriod] {
        let slices = try slices(
            entries: entries,
            endAsOf: endAsOf,
            kind: kind,
            calendar: calendar,
            settings: settings
        )

        return try await withThrowingTaskGroup(
            of: (Int, EquityPeriod).self
        ) { group in
            for (index, slice) in slices.enumerated() {
                group.addTask {
                    (
                        index,
                        EquityPeriod(
                            label: slice.label,
                            bundle: try assemble(slice.window),
                            asOf: slice.asOf
                        )
                    )
                }
            }

            var periods: [(Int, EquityPeriod)] = []
            for try await period in group {
                periods.append(period)
            }

            return periods
                .sorted { $0.0 < $1.0 }
                .map(\.1)
        }
    }
}
