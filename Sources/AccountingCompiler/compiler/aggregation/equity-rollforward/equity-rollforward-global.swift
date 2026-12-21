import Accounting
import Foundation

// CONCURRENT VERSION
internal struct EquityPeriodPieces: Sendable {
    let moveOwners: [Int]
    let deltas: [Int: OwnerDelta]
    let alloc: ProfitAllocation
    let closingByOwner: [Int: Decimal]
    let openingTotal: Decimal
    let closingTotal: Decimal
}

extension OwnerEquity.Rollforward {
    public static func global_rollforward(
        history: [EquityPeriod],           // FULL chronological history you want to solve
        chart: CompiledChart,
        entities: EntityStore,
        cfg: EquityRollforwardConfig
    ) throws -> [PeriodRollforward] {
        precondition(!history.isEmpty, "history must not be empty")

        let maps = ChartMaps(chart: chart)

        let earliest = history[0]

        var beginByOwner = try buildEarliestBeginMap(
            earliest: earliest,
            chart: chart,
            entities: entities,
            cfg: cfg,
            maps: maps
        )

        var out: [PeriodRollforward] = []
        out.reserveCapacity(history.count)

        // Forward pass across the entire history
        for i in history.indices {
            let p = history[i]
            let (moveOwners, deltas, alloc) = try buildOwnerDeltas(bundle: p.bundle, chart: chart, entities: entities, asOf: p.asOf, cfg: cfg, maps: maps)
            let closeOwners = Set(equityClosingByOwner(bundle: p.bundle, cfg: cfg, maps: maps).keys)
            var owners = Array(Set(moveOwners).union(beginByOwner.keys).union(closeOwners))
            owners.sort()

            // Compute per-owner END and carry forward
            var endByOwner: [Int: Decimal] = [:]
            for oid in owners {
                let d = deltas[oid] ?? OwnerDelta(stort: 0, onttrek: 0, winst: 0)
                endByOwner[oid] = (beginByOwner[oid] ?? 0) + d.delta
            }

            // Presentation totals (display only)
            let (openTotal, closeTotal) = equityPresentationTotals(periodIndex: i, periods: history, chart: chart, cfg: cfg, maps: maps)

            // Allocation note
            var note: [Int: (Decimal, Decimal)] = [:]
            for oid in owners {
                let amt = alloc.usedAmounts[oid] ?? 0
                let pct = alloc.usePosted
                    ? ((alloc.niTotal == 0) ? 0 : (amt / alloc.niTotal))
                    : (alloc.effectivePercents[oid] ?? 0)
                note[oid] = (pct, amt)
            }

            // Pack a row
            let row = PeriodRollforward(
                asOf: p.asOf,
                owners: owners,
                beginByOwner: beginByOwner,
                deltas: deltas,
                endByOwner: endByOwner,
                niTotal: alloc.niTotal,
                winstSource: alloc.source,
                allocationNote: note,
                openingTotal: openTotal,
                closingTotal: closeTotal
            )
            out.append(row)

            beginByOwner = endByOwner
        }

        return out
    }

    public static func global_rollforward_concurrent(
        history: [EquityPeriod],
        chart: CompiledChart,
        entities: EntityStore,
        cfg: EquityRollforwardConfig
    ) async throws -> [PeriodRollforward] {
        precondition(!history.isEmpty, "history must not be empty")

        let maps = ChartMaps(chart: chart)

        let earliest = history[0]

        var beginByOwner = try buildEarliestBeginMap(
            earliest: earliest,
            chart: chart,
            entities: entities,
            cfg: cfg,
            maps: maps
        )

        // 1) Precompute heavy per-period pieces in parallel
        var pieces = Array<EquityPeriodPieces?>(repeating: nil, count: history.count)

        try await withThrowingTaskGroup(of: (Int, EquityPeriodPieces).self) { group in
            for i in history.indices {
                let period = history[i]
                group.addTask { [i, period, chart, entities, cfg, maps] in
                    let (moveOwners, deltas, alloc) = try buildOwnerDeltas(
                        bundle: period.bundle,
                        chart: chart,
                        entities: entities,
                        asOf: period.asOf,
                        cfg: cfg,
                        maps: maps
                    )

                    let closingByOwner = equityClosingByOwner(
                        bundle: period.bundle,
                        cfg: cfg,
                        maps: maps
                    )

                    let (openTotal, closeTotal) = equityPresentationTotals(
                        periodIndex: i,
                        // periods: [period],   // or pass history + i if that function really needs the whole array
                        periods: history,   // or pass history + i if that function really needs the whole array
                        chart: chart,
                        cfg: cfg,
                        maps: maps
                    )

                    let piece = EquityPeriodPieces(
                        moveOwners: moveOwners,
                        deltas: deltas,
                        alloc: alloc,
                        closingByOwner: closingByOwner,
                        openingTotal: openTotal,
                        closingTotal: closeTotal
                    )
                    return (i, piece)
                }
            }

            for try await (i, piece) in group {
                pieces[i] = piece
            }
        }

        // 2) Sequential forward pass: carry BEGIN → END (math identical to sync)
        var out: [PeriodRollforward] = []
        out.reserveCapacity(history.count)

        for i in history.indices {
            guard let piece = pieces[i] else {
                fatalError("Missing precomputed equity period piece for index \(i)")
            }

            let moveOwners = piece.moveOwners
            let deltas = piece.deltas
            let alloc = piece.alloc
            let closingByOwner = piece.closingByOwner

            let closeOwners = Set(closingByOwner.keys)
            var owners = Array(Set(moveOwners).union(beginByOwner.keys).union(closeOwners))
            owners.sort()

            // END = BEGIN + Δ per owner
            var endByOwner: [Int: Decimal] = [:]
            for oid in owners {
                let d = deltas[oid] ?? OwnerDelta(stort: 0, onttrek: 0, winst: 0)
                endByOwner[oid] = (beginByOwner[oid] ?? 0) + d.delta
            }

            let openTotal = piece.openingTotal
            let closeTotal = piece.closingTotal

            // Allocation note
            var note: [Int: (Decimal, Decimal)] = [:]
            for oid in owners {
                let amt = alloc.usedAmounts[oid] ?? 0
                let pct = alloc.usePosted
                    ? ((alloc.niTotal == 0) ? 0 : (amt / alloc.niTotal))
                    : (alloc.effectivePercents[oid] ?? 0)
                note[oid] = (pct, amt)
            }

            let row = PeriodRollforward(
                asOf: history[i].asOf,
                owners: owners,
                beginByOwner: beginByOwner,
                deltas: deltas,
                endByOwner: endByOwner,
                niTotal: alloc.niTotal,
                winstSource: alloc.source,
                allocationNote: note,
                openingTotal: openTotal,
                closingTotal: closeTotal
            )

            out.append(row)
            beginByOwner = endByOwner
        }

        return out
    }
}
