import Accounting
import Foundation

extension OwnerEquity.Rollforward {
    public static func report(
        title: String = "Equity rollforward (backsolved)",
        allPeriods: [EquityPeriod],
        chart: CompiledChart,
        entities: EntityStore,
        view: ClosedRange<Int>? = nil,
        config cfg: EquityRollforwardConfig = .init()
    ) throws -> EquityRollforwardReport {
        guard !allPeriods.isEmpty else {
            return .init(
                title: title,
                periods: [],
                anchorMessages: [],
                diagnostics: []
            )
        }

        let maps = ChartMaps(chart: chart)

        let anchorMessages = Self.equityAnchorMessages(
            earliest: allPeriods[0],
            cfg: cfg,
            maps: maps
        )

        let solved = try Self.global_rollforward(
            history: allPeriods,
            chart: chart,
            entities: entities,
            cfg: cfg
        )

        let indices: [Int]
        if let viewRange = view {
            let clampedLower = max(viewRange.lowerBound, allPeriods.startIndex)
            let clampedUpper = min(viewRange.upperBound, allPeriods.endIndex - 1)
            indices = Array(clampedLower...clampedUpper)
        } else {
            indices = Array(allPeriods.indices)
        }

        let periods = try indices.map { i in
            let period = allPeriods[i]
            let rows = solved[i]

            let breakdown = buildDrawingsBreakdown(
                bundle: period.bundle,
                chart: chart,
                groups: cfg.defaultDrawingGroups
            )

            let drawings = try makeEquityDrawingsBreakdownReport(
                breakdown: breakdown,
                owners: rows.owners,
                deltas: rows.deltas,
                asOf: period.asOf,
                entities: entities,
                digits: cfg.fractionDigits
            )

            let unassignedEquity = unassignedEquityAmount(
                period,
                chart: chart,
                cfg: cfg
            )

            return EquityReportPeriod(
                label: period.label,
                rows: rows,
                drawings: drawings,
                unassignedEquity: unassignedEquity
            )
        }

        var diagnostics: [EquityDiagnostic] = []

        for i in allPeriods.indices {
            let period = allPeriods[i]
            let rows = solved[i]

            if i == 0 {
                diagnostics.append(
                    .ownerMap(
                        kind: .info,
                        periodLabel: period.label,
                        message: "BEGIN map for earliest period",
                        map: rows.beginByOwner
                    )
                )
            }

            let closingByOwner = Self.equityClosingByOwner(
                bundle: period.bundle,
                cfg: cfg,
                maps: maps
            )

            if !closingByOwner.isEmpty {
                let endSum = rows.endByOwner.values.reduce(0, +)
                let closeSum = closingByOwner.values.reduce(0, +)

                if absD(endSum - closeSum) > 0.01 {
                    let diffMap = rows.owners.reduce(into: [Int: Decimal]()) { acc, oid in
                        acc[oid] = (rows.endByOwner[oid] ?? 0) - (closingByOwner[oid] ?? 0)
                    }

                    diagnostics.append(
                        .init(
                            kind: .warning,
                            periodLabel: period.label,
                            message: "Per-owner END sum \(fmtDec(endSum)) != AE closing \(fmtDec(closeSum)); delta = \(fmtDec(endSum - closeSum))"
                        )
                    )

                    diagnostics.append(
                        .ownerMap(
                            kind: .warning,
                            periodLabel: period.label,
                            message: "Per-owner (END − CLOSING)",
                            map: diffMap
                        )
                    )
                }
            }
        }

        return .init(
            title: title,
            periods: periods,
            anchorMessages: anchorMessages,
            diagnostics: diagnostics
        )
    }

    public static func report_async(
        title: String = "Equity rollforward (backsolved)",
        allPeriods: [EquityPeriod],
        chart: CompiledChart,
        entities: EntityStore,
        view: ClosedRange<Int>? = nil,
        config cfg: EquityRollforwardConfig = .init()
    ) async throws -> EquityRollforwardReport {
        guard !allPeriods.isEmpty else {
            return .init(
                title: title,
                periods: [],
                anchorMessages: [],
                diagnostics: []
            )
        }

        let maps = ChartMaps(chart: chart)

        let anchorMessages = Self.equityAnchorMessages(
            earliest: allPeriods[0],
            cfg: cfg,
            maps: maps
        )

        let solved = try await Self.global_rollforward_concurrent(
            history: allPeriods,
            chart: chart,
            entities: entities,
            cfg: cfg
        )

        let indices: [Int]
        if let viewRange = view {
            let clampedLower = max(viewRange.lowerBound, allPeriods.startIndex)
            let clampedUpper = min(viewRange.upperBound, allPeriods.endIndex - 1)
            indices = Array(clampedLower...clampedUpper)
        } else {
            indices = Array(allPeriods.indices)
        }

        let periods = try indices.map { i in
            let period = allPeriods[i]
            let rows = solved[i]

            let breakdown = buildDrawingsBreakdown(
                bundle: period.bundle,
                chart: chart,
                groups: cfg.defaultDrawingGroups
            )

            let drawings = try makeEquityDrawingsBreakdownReport(
                breakdown: breakdown,
                owners: rows.owners,
                deltas: rows.deltas,
                asOf: period.asOf,
                entities: entities,
                digits: cfg.fractionDigits
            )

            let unassignedEquity = unassignedEquityAmount(
                period,
                chart: chart,
                cfg: cfg
            )

            return EquityReportPeriod(
                label: period.label,
                rows: rows,
                drawings: drawings,
                unassignedEquity: unassignedEquity
            )
        }

        var diagnostics: [EquityDiagnostic] = []

        for i in allPeriods.indices {
            let period = allPeriods[i]
            let rows = solved[i]

            if i == 0 {
                diagnostics.append(
                    .ownerMap(
                        kind: .info,
                        periodLabel: period.label,
                        message: "BEGIN map for earliest period",
                        map: rows.beginByOwner
                    )
                )
            }

            let closingByOwner = Self.equityClosingByOwner(
                bundle: period.bundle,
                cfg: cfg,
                maps: maps
            )

            if !closingByOwner.isEmpty {
                let endSum = rows.endByOwner.values.reduce(0, +)
                let closeSum = closingByOwner.values.reduce(0, +)

                if absD(endSum - closeSum) > 0.01 {
                    let diffMap = rows.owners.reduce(into: [Int: Decimal]()) { acc, oid in
                        acc[oid] = (rows.endByOwner[oid] ?? 0) - (closingByOwner[oid] ?? 0)
                    }

                    diagnostics.append(
                        .init(
                            kind: .warning,
                            periodLabel: period.label,
                            message: "Per-owner END sum \(fmtDec(endSum)) != AE closing \(fmtDec(closeSum)); delta = \(fmtDec(endSum - closeSum))"
                        )
                    )

                    diagnostics.append(
                        .ownerMap(
                            kind: .warning,
                            periodLabel: period.label,
                            message: "Per-owner (END − CLOSING)",
                            map: diffMap
                        )
                    )
                }
            }
        }

        return .init(
            title: title,
            periods: periods,
            anchorMessages: anchorMessages,
            diagnostics: diagnostics
        )
    }
}
