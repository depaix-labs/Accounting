import Accounting
import AccountingCompiler
import AccountingV2
import Foundation

/// Equity per owner from `ec equity` and from V2, period by period from the first entry:
/// V2 starts from an empty position and carries its closing state forward through
/// `Equity.Continuation` and `Equity.Advancement`.
public enum V2EquityComparison {
    public struct Amounts: Sendable, Equatable {
        public var opening: Decimal = 0
        public var contributions: Decimal = 0
        public var drawings: Decimal = 0
        public var profit: Decimal = 0
        public var closing: Decimal = 0

        public init() {}

        /// Movements are shown, but only opening and closing are compared: V2 routes a collapsed
        /// owner's capital at the boundary, `ec` through its movements.
        func differs(from other: Amounts, by tolerance: Decimal) -> Bool {
            [opening - other.opening, closing - other.closing].contains { $0.magnitude > tolerance }
        }
    }

    public struct Owner: Sendable {
        public let name: String
        public let ec: Amounts
        public let v2: Amounts
        /// What V2 still attributes to the recorded owner, before routing a collapsed owner on.
        public let v2Direct: Decimal
    }

    public struct Report: Sendable {
        public let label: String
        public let owners: [Owner]
        public let differs: Bool
    }

    public static func compare(
        _ books: V2Books,
        result: EntryCompileDriver.Result,
        settings: EntryCompilerSettings,
        calendar: Calendar,
        kind: PeriodKind = .quarter,
        through end: Date,
        entity business: BusinessEntity = .vof,
        tolerance: Decimal = Decimal(string: "0.005")!
    ) throws -> [Report] {
        // ec, exactly as `ec equity --history`.
        let source = books.source
        let periods = try EquityRollforward.history_from_inception(
            entries: result.entries,
            endAsOf: end,
            kind: kind,
            calendar: calendar,
            settings: settings
        ) { window in
            try NativeBundleBuilder.buildPeriodBundle(
                source: source,
                kind: kind,
                window: window,
                cut: AssembleCut(target: .L3, includeCodes: [], includeIntermediates: true, omitZerosBeyondLevel1: true),
                omslag: .apply,
                entity: business,
                calendar: calendar
            )
        }
        let report = try EquityRollforward.report(
            allPeriods: periods,
            chart: source.chart,
            entities: result.entities,
            config: settings.makeEquityRollforwardConfig(entity: business)
        )
        let keyByID = Dictionary(uniqueKeysWithValues: result.entities.idIndex.map { ($1, $0) })
        let ownerNames = ownerNameMap(result.entities)

        // V2.
        guard let ownership = books.ownership else { return [] }
        let capital = business.capitalRoots
        let contributions: Set<AccountingV2.Account.Reference> = [try .init(capital.contributionRootCode)]
        let drawings: Set<AccountingV2.Account.Reference> = [try .init(capital.drawingRootCode)]
        let equity = try AccountingV2.Account.Reference(business.periodOpeningRouting.equityAnchorCode)
        let owners = Set(ownership.portfolio.histories.map(\.owner))
        let policy = AccountingV2.Ownership.Allocation.Policy(basis: .timeline, attribution: .effective)

        var previous: AccountingV2.Equity.Projection.ClosingState?
        var reports: [Report] = []
        for period in periods {
            let from = periodStart(for: period.asOf, kind: kind, calendar: calendar)
            let until = period.asOf.addingTimeInterval(1)
            let span = try AccountingV2.Period(.init(ledger: books.ledger, start: from, end: until))
            let allocation = try AccountingV2.Ownership.Allocation().evaluate(.init(
                period: span, ownership: ownership, policy: policy
            ))

            var v2: [AccountingV2.Entity.Reference: Amounts] = [:]
            var direct: [AccountingV2.Entity.Reference: Decimal] = [:]
            let movements: [AccountingV2.Equity.Rollforward.Movement]
            let opening: [AccountingV2.Entity.Reference: Decimal]
            let closing: [AccountingV2.Entity.Reference: Decimal]
            if let state = previous {
                let continued = try AccountingV2.Equity.Continuation().evaluate(.init(previous: state, allocation: allocation))
                let advanced = try AccountingV2.Equity.Advancement().evaluate(.init(
                    opening: continued, contributions: contributions, drawings: drawings
                ))
                opening = continued.effectiveOpening
                closing = advanced.effectiveClosing
                direct = advanced.directClosing
                movements = advanced.movements
                previous = advanced.closingState
            } else {
                let empty = try AccountingV2.PositionState(.init(
                    chart: books.chart,
                    entities: books.entities,
                    boundary: from,
                    cells: [],
                    provenance: .init(result: .init("ec.books.inception"), inputs: [])
                ))
                let rollforward = try AccountingV2.Equity.Rollforward().evaluate(.init(
                    anchor: .init(position: empty, account: equity, owners: owners),
                    allocation: allocation,
                    contributions: contributions,
                    drawings: drawings
                ))
                let projection = try AccountingV2.Equity.Projection().evaluate(.init(rollforward: rollforward))
                opening = [:]
                closing = projection.effectiveClosing
                direct = projection.directClosing
                movements = rollforward.movements
                previous = projection.closingState
            }
            for owner in owners {
                var amounts = Amounts()
                amounts.opening = opening[owner] ?? 0
                amounts.closing = closing[owner] ?? 0
                for movement in movements where movement.owner == owner {
                    if movement.kind == .contribution {
                        amounts.contributions += movement.amount
                    } else {
                        amounts.drawings += movement.amount
                    }
                }
                amounts.profit = amounts.closing - amounts.opening - amounts.contributions + amounts.drawings
                v2[owner] = amounts
            }

            // Side by side, per owner.
            guard let rendered = report.periods.first(where: { $0.label == period.label })?.rows else { continue }
            var rows: [Owner] = []
            var differs = false
            var names: [AccountingV2.Entity.Reference: String] = [:]
            var ec: [AccountingV2.Entity.Reference: Amounts] = [:]
            // `ec`'s effective view: a collapsing owner divided over the others, as the report shows it.
            let effective = try buildEffectiveEquityAllocation(rows: rendered, entities: result.entities, names: ownerNames)
            for node in effective.nodes {
                guard let key = keyByID[node.ownerId], let reference = books.references[key] else { continue }
                names[reference] = key.identifier(displaying: .fullchain)
                var amounts = Amounts()
                amounts.opening = node.primary.begin
                amounts.contributions = node.primary.stort
                amounts.drawings = node.primary.onttrek
                amounts.profit = node.primary.winst
                amounts.closing = node.primary.end
                ec[reference] = amounts
            }
            for owner in Set(ec.keys).union(v2.keys) {
                let name = names[owner] ?? result.entities.byFull.keys.first { books.references[$0] == owner }?.identifier(displaying: .fullchain) ?? "?"
                let row = Owner(name: name, ec: ec[owner] ?? Amounts(), v2: v2[owner] ?? Amounts(), v2Direct: direct[owner] ?? 0)
                if row.ec.differs(from: row.v2, by: tolerance) { differs = true }
                rows.append(row)
            }
            reports.append(Report(label: period.label, owners: rows.sorted { $0.name < $1.name }, differs: differs))
        }
        return reports
    }
}
