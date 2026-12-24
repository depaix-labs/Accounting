import Accounting
import Errors
import Foundation

public enum FigureError: SemanticError, ErrorNamespaced, Equatable, Sendable {
    case period(Figure, FigurePeriod)
    case notCalculated(Figure)
    case unclassified([String])
    case noKIA(year: Int)
    case noOwners(Figure)
    /// The owner's share is itself divided over others.
    case divided(String)
    /// The owners together don't make the figure of the business.
    case unassigned(Figure, FigurePeriod, Decimal)

    public static let errorNamespace = "accounting.figures"

    public var errorCode: String {
        switch self {
        case .period: "period"
        case .notCalculated: "not_calculated"
        case .unclassified: "unclassified"
        case .noKIA: "no_kia"
        case .noOwners: "no_owners"
        case .divided: "divided"
        case .unassigned: "unassigned"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .period(let figure, let period):
            .init(message: "\(figure.rawValue) exists per \(figure.periods.map(\.rawValue).joined(separator: " or ")), not for \(period).")
        case .notCalculated(let figure):
            .init(message: "\(figure.rawValue) has no calculation of its own.")
        case .unclassified(let assets):
            .init(
                message: "The calculation leaves out assets without a category: \(assets.joined(separator: ", ")).",
                recoverySuggestion: "Give each a category in its metadata."
            )
        case .noKIA(let year):
            .init(message: "The KIA table of \(year) isn't in ec.")
        case .noOwners(let figure):
            .init(message: "\(figure.rawValue) isn't divided over the owners.")
        case .divided(let owner):
            .init(message: "The share of \(owner) is divided over other owners; ask for one of them.")
        case .unassigned(let figure, let period, let amount):
            .init(
                message: "\(amount) of \(figure.rawValue) in \(period) belongs to no owner, so it can't be divided.",
                recoverySuggestion: "Book it on an owner."
            )
        }
    }
}

/// Reads every `Figure` from the report that produces it. Nothing is calculated here, so a figure
/// can't differ from its report. What a period needs is kept, so asking for more figures is cheap.
public struct Figures {
    private let source: PeriodSource
    private let calendar: Calendar
    private let depreciationAccounts: Set<String>

    private var bundles: [FigurePeriod: StatementBundle] = [:]
    private var statements: [FigurePeriod: [IBVOFField: Decimal]] = [:]
    private var fixedAssets: [FigurePeriod: FixedAssets] = [:]
    private var returns: [FigurePeriod: VATFilingReport] = [:]
    private var equity: [FigurePeriod: [EntityKey: EquityOwnerAmounts]] = [:]

    private struct FixedAssets {
        let reconciliation: AssetFilingReconciliationReport
        let depreciation: Decimal
        /// The report has no line for these, so its totals leave them out.
        let unclassified: [String]
    }

    public init(
        _ result: EntryCompileDriver.Result,
        calendar: Calendar
    ) throws {
        self.source = try PeriodSource(result)
        self.calendar = calendar
        self.depreciationAccounts = Set(
            try result.entities.linkDepreciation(using: result.accounts).values.map(\.account.code)
        )
    }

    /// The figure as the books give it today.
    public mutating func value(
        _ figure: Figure,
        in period: FigurePeriod
    ) throws -> Decimal {
        guard figure.periods.contains(period.kind) else {
            throw FigureError.period(figure, period)
        }

        let value: Decimal = switch figure {
        case .netTurnover: try statement(.netTurnover, in: period)
        case .costOfRevenue: try statement(.costOfRevenue, in: period)
        case .grossProfit: try statement(.netTurnover, in: period) - statement(.costOfRevenue, in: period)
        case .operatingExpenses: try statement(.operatingExpenses, in: period)
        case .depreciationExpenses: try statement(.depreciationExpenses, in: period)
        case .financialResult: try statement(.financialResult, in: period)
        case .netProfit: try statement(.netProfit, in: period)
        case .privateContributions: try statement(.privateContributions, in: period)
        case .privateWithdrawals: try statement(.privateWithdrawals, in: period)
        case .assets: try statement(.assets, in: period)
        case .equity: try statement(.equity, in: period)
        case .liabilities: try statement(.liabilities, in: period)

        case .fixedAssetCost: try reconciled(.closingGrossCost, \.ledger, in: period)
        case .fixedAssetInvestments: try reconciled(.periodInvestments, \.ledger, in: period)
        case .fixedAssetBookValue: try reconciled(.closingCarryingAmount, \.ledger, in: period)
        case .fixedAssetDepreciation: bookedDepreciation(in: period)

        case .vatTurnover: try vatReturn(period).turnoverRows.reduce(0) { $0 + $1.amount }
        case .vatOutput: try -vat(.output, in: period)
        case .vatPrivateUse: try -vat(.privateUse, in: period)
        case .vatDeductible: try vat(.deductible, in: period)
        case .vatDue: try -vatReturn(period).reconciliation.currentReturnRaw

        case .kiaInvestments: try kia(period.year).qualifyingInvestmentTotal
        case .kiaDeduction: try kia(period.year).deduction
        }
        return Money.round(value)
    }

    /// The figure as `ec` calculates it from the configured assets.
    public mutating func calculation(
        of figure: Figure,
        in period: FigurePeriod
    ) throws -> Decimal {
        guard figure.isCalculated else {
            throw FigureError.notCalculated(figure)
        }
        let unclassified = try assets(period).unclassified
        guard unclassified.isEmpty else {
            throw FigureError.unclassified(unclassified)
        }

        let value: Decimal = switch figure {
        case .fixedAssetCost: try reconciled(.closingGrossCost, \.projected, in: period)
        case .fixedAssetInvestments: try reconciled(.periodInvestments, \.projected, in: period)
        case .fixedAssetBookValue: try reconciled(.closingCarryingAmount, \.projected, in: period)
        case .fixedAssetDepreciation: try assets(period).depreciation
        default: throw FigureError.notCalculated(figure)
        }
        return Money.round(value)
    }

    // MARK: - Owners

    /// Everyone with a share of their own at the end of the period.
    public func owners(
        in period: FigurePeriod
    ) -> [EntityKey] {
        source.result.entities.byFull
            .filter { $0.value.ownership != nil && !isDivided($0.key, in: period) }
            .map(\.key)
            .sorted { $0.identifier(displaying: .fullchain) < $1.identifier(displaying: .fullchain) }
    }

    /// The part of one owner, after what is divided over the owners. Refused when the owners together
    /// don't make the figure of the business. Compared before rounding: rounded parts can be a cent off.
    public mutating func value(
        _ figure: Figure,
        of owner: EntityKey,
        in period: FigurePeriod
    ) throws -> Decimal {
        guard figure.hasOwners else {
            throw FigureError.noOwners(figure)
        }
        let whole = try value(figure, in: period)
        guard !isDivided(owner, in: period) else {
            throw FigureError.divided(owner.identifier(displaying: .fullchain))
        }

        let known = owners(in: period)
        let parts = try parts(of: figure, in: period).filter { known.contains($0.key) }
        let missing = Money.round(whole - parts.values.reduce(0, +))
        guard missing == 0 else {
            throw FigureError.unassigned(figure, period, missing)
        }
        return Money.round(parts[owner] ?? 0)
    }

    private func isDivided(
        _ owner: EntityKey,
        in period: FigurePeriod
    ) -> Bool {
        let end = period.window(in: calendar).to ?? .distantFuture
        return source.result.entities.byFull[owner]?.ownership?.divisions(on: end).isEmpty == false
    }

    private mutating func parts(
        of figure: Figure,
        in period: FigurePeriod
    ) throws -> [EntityKey: Decimal] {
        switch figure {
        case .netProfit: return try equity(period).mapValues(\.winst)
        case .privateContributions: return try equity(period).mapValues(\.stort)
        case .privateWithdrawals: return try equity(period).mapValues(\.onttrek)
        case .equity: return try equity(period).mapValues(\.end)

        case .kiaInvestments, .kiaDeduction:
            let kia = try kia(period.year)
            var parts: [EntityKey: Decimal] = [:]
            for share in kia.qualifiedAssets.flatMap(\.shares) {
                guard let owner = share.owner else { continue }
                parts[try source.result.entities.resolve(owner, at: nil).key, default: 0] += share.amount
            }
            guard figure == .kiaDeduction else { return parts }
            guard kia.qualifyingInvestmentTotal > 0 else { return [:] }
            return parts.mapValues { $0 * kia.deduction / kia.qualifyingInvestmentTotal }

        default:
            throw FigureError.noOwners(figure)
        }
    }

    /// As `ec equity` follows it: from the first entry, in periods of the same kind.
    private mutating func equity(
        _ period: FigurePeriod
    ) throws -> [EntityKey: EquityOwnerAmounts] {
        if let known = equity[period] { return known }
        guard let first = source.result.linked.map(\.date).min() else { return [:] }

        var history: [EquityPeriod] = []
        for step in period.since(first, calendar: calendar) {
            guard let end = step.window(in: calendar).to else { continue }
            history.append(EquityPeriod(label: "\(step)", bundle: try bundle(step), asOf: end))
        }
        guard !history.isEmpty else { return [:] }

        let entities = source.result.entities
        guard let last = try EquityRollforward.global_rollforward(
            history: history,
            chart: source.chart,
            entities: entities,
            cfg: .init()
        ).last else { return [:] }

        let nodes = try buildEffectiveEquityAllocation(rows: last, entities: entities, names: [:]).nodes
        let amounts = Dictionary(uniqueKeysWithValues: nodes.map { ($0.ownerId, $0.primary) })
        let found = entities.idIndex.compactMapValues { amounts[$0] }
        equity[period] = found
        return found
    }

    // MARK: - Reports

    private mutating func bundle(
        _ period: FigurePeriod
    ) throws -> StatementBundle {
        if let known = bundles[period] { return known }

        let kind: PeriodKind = switch period.kind {
        case .year: .year
        case .quarter: .quarter
        case .month: .month
        }
        let bundle = try NativeBundleBuilder.buildPeriodBundle(
            source: source,
            kind: kind,
            window: period.window(in: calendar),
            cut: AssembleCut(
                target: .L3,
                includeCodes: [],
                includeIntermediates: true,
                omitZerosBeyondLevel1: true
            ),
            omslag: .apply,
            calendar: calendar
        )
        bundles[period] = bundle
        return bundle
    }

    /// 0 when the report leaves the line out.
    private mutating func statement(
        _ field: IBVOFField,
        in period: FigurePeriod
    ) throws -> Decimal {
        if let known = statements[period] { return known[field] ?? 0 }

        let overview = try RGSAssembler.ibVOFOverview(bundle: bundle(period), chart: source.chart)
        let amounts = Dictionary(
            uniqueKeysWithValues: overview.sections.flatMap(\.rows).map { ($0.field, $0.amount) }
        )
        statements[period] = amounts
        return amounts[field] ?? 0
    }

    private mutating func assets(
        _ period: FigurePeriod
    ) throws -> FixedAssets {
        if let known = fixedAssets[period] { return known }

        let overview = try AssetViews.AssetsOverviewBuilder.build(
            result: source.result,
            period: period.window(in: calendar),
            calendar: calendar
        )
        let found = FixedAssets(
            reconciliation: AssetViews.AssetFilingReconciliationBuilder.build(
                overview: overview,
                chart: source.chart,
                bundle: try bundle(period)
            ),
            depreciation: overview.groups
                .filter { [.tangibleFixedAssets, .intangibleFixedAssets].contains($0.section) }
                .reduce(0) { $0 + $1.totals.periodDepreciation },
            unclassified: overview.summary.unclassifiedNonZeroRows.map {
                $0.entityKey.identifier(displaying: .fullchain)
            }
        )
        fixedAssets[period] = found
        return found
    }

    private mutating func reconciled(
        _ metric: AssetFilingReconciliationMetric,
        _ side: KeyPath<AssetFilingReconciliationRow, Decimal>,
        in period: FigurePeriod
    ) throws -> Decimal {
        try assets(period).reconciliation.rows
            .filter { $0.metric == metric }
            .reduce(0) { $0 + $1[keyPath: side] }
    }

    /// On the depreciation accounts of the assets, so the result of a sale isn't in it.
    private func bookedDepreciation(
        in period: FigurePeriod
    ) -> Decimal {
        filterEntries(source.result.linked, within: period.window(in: calendar))
            .flatMap(\.lines)
            .filter { depreciationAccounts.contains($0.account.code) }
            .reduce(0) { $0 + $1.signedAmount }
    }

    private mutating func vatReturn(
        _ period: FigurePeriod
    ) throws -> VATFilingReport {
        if let known = returns[period] { return known }

        let window = period.window(in: calendar)
        let report = try VATFilingBuilder.build(
            linkedEntries: source.result.linked,
            chart: source.chart,
            window: window,
            targetPeriod: VATFilingBuilder.period(containing: window.from!, calendar: calendar),
            statusQuarter: nil,
            balanceSheetNetPosition: nil,
            calendar: calendar
        )
        returns[period] = report
        return report
    }

    /// Ledger sign: what is owed is negative.
    private mutating func vat(
        _ family: VATFilingFamily,
        in period: FigurePeriod
    ) throws -> Decimal {
        try vatReturn(period).vatRows
            .filter { $0.family == family }
            .reduce(0) { $0 + $1.rawVAT }
    }

    private func kia(
        _ year: Int
    ) throws -> KIAProjectionResult {
        guard let config = KIAConfigs.netherlands(year: year) else {
            throw FigureError.noKIA(year: year)
        }
        return KIAProjection.run(
            entities: source.result.entities,
            request: KIAProjectionRequest(period: .init(taxYear: year), config: config),
            calendar: calendar
        )
    }
}
