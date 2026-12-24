import Accounting
import Foundation

public extension RGSAssembler {
    static func ibVOFOverview(
        _ title: String = "IB VOF overview",
        bundle: StatementBundle,
        chart: CompiledChart,
        businessEntity: BusinessEntity = .vof,
        minAbs: Decimal = 0
    ) throws -> IBVOFOverview {
        let maps = try RGSAssembler.makeMaps(from: chart)

        let resolver = CanonicalRootAmountResolver(
            chart: chart,
            bundle: bundle,
            maps: maps,
            omslag: .apply,
            minAbs: minAbs
        )

        let fallbackNetIncome = resolver.shownAmount(
            for: businessEntity.autoCloseTargets().netIncomeCode
        )

        let analytics: BundleAnalytics
        if let existing = bundle.analytics {
            analytics = existing
        } else {
            analytics = try RGSAssembler.makeAnalytics(
                chart: chart,
                bundle: bundle,
                businessEntity: businessEntity,
                omslag: .apply,
                netIncome: fallbackNetIncome
            )
        }

        let winst = analytics.ratios?.netIncome ?? fallbackNetIncome
        let roots = businessEntity.analyticsRoots

        var resultRows: [IBVOFOverview.Row] = []

        let omzet = resolver.shownAmount(
            for: roots.netTurnoverCode
        )
        let kostprijs = resolver.shownAmount(
            for: roots.costOfRevenueCode
        )
        let bedrijfskosten = resolver.shownAmount(
            for: roots.operatingExpensesCode
        )
        let afschrijvingen = resolver.shownAmount(
            for: roots.depreciationExpensesCode
        )
        let financieel = resolver.shownAmount(
            for: roots.financialResultCode
        )

        if let omzet {
            resultRows.append(
                .init(
                    field: .netTurnover,
                    label: "Netto-omzet",
                    amount: omzet,
                    sourceCodes: [roots.netTurnoverCode]
                )
            )
        }

        if let kostprijs {
            resultRows.append(
                .init(
                    field: .costOfRevenue,
                    label: "Kostprijs van de omzet",
                    amount: kostprijs,
                    sourceCodes: [roots.costOfRevenueCode]
                )
            )
        }

        if let omzet, let kostprijs {
            resultRows.append(
                .init(
                    field: .grossProfit,
                    label: "Brutowinst",
                    amount: omzet - kostprijs,
                    sourceCodes: [
                        roots.netTurnoverCode,
                        roots.costOfRevenueCode
                    ],
                    derived: true,
                    note: "Derived as netto-omzet minus kostprijs van de omzet."
                )
            )
        }

        if let bedrijfskosten {
            resultRows.append(
                .init(
                    field: .operatingExpenses,
                    label: "Overige bedrijfskosten",
                    amount: bedrijfskosten,
                    sourceCodes: [roots.operatingExpensesCode]
                )
            )
        }

        if let afschrijvingen {
            resultRows.append(
                .init(
                    field: .depreciationExpenses,
                    label: "Afschrijvingen",
                    amount: afschrijvingen,
                    sourceCodes: [roots.depreciationExpensesCode]
                )
            )
        }

        if let bedrijfskosten, let afschrijvingen {
            resultRows.append(
                .init(
                    field: .totalBusinessExpenses,
                    label: "Totale bedrijfskosten",
                    amount: bedrijfskosten + afschrijvingen,
                    sourceCodes: [
                        roots.operatingExpensesCode,
                        roots.depreciationExpensesCode
                    ],
                    derived: true,
                    note: "Derived as overige bedrijfskosten plus afschrijvingen."
                )
            )
        }

        if let financieel {
            resultRows.append(
                .init(
                    field: .financialResult,
                    label: "Financiële baten en lasten",
                    amount: financieel,
                    sourceCodes: [roots.financialResultCode]
                )
            )
        }

        if let winst {
            resultRows.append(
                .init(
                    field: .netProfit,
                    label: "Winstsaldo",
                    amount: winst,
                    sourceCodes: [businessEntity.autoCloseTargets().netIncomeCode],
                    note: "Taken from analytics net-income when available, otherwise from the configured auto-close net-income node."
                )
            )
        }

        // The whole groups: private use of assets and private costs are withdrawals too.
        let capital = businessEntity.capitalRoots
        var capitalRows: [IBVOFOverview.Row] = []

        if let stortingen = resolver.shownAmount(
            for: capital.contributionRootCode
        ) {
            capitalRows.append(
                .init(
                    field: .privateContributions,
                    label: "Privéstortingen",
                    amount: stortingen,
                    sourceCodes: [capital.contributionRootCode]
                )
            )
        }

        if let onttrekkingen = resolver.shownAmount(
            for: capital.drawingRootCode
        ) {
            capitalRows.append(
                .init(
                    field: .privateWithdrawals,
                    label: "Privéonttrekkingen",
                    amount: onttrekkingen,
                    sourceCodes: [capital.drawingRootCode]
                )
            )
        }

        let balanceRows: [IBVOFOverview.Row] = [
            .init(
                field: .assets,
                label: "Activa",
                amount: analytics.l2Totals.assets,
                derived: true,
                note: "Taken from bundle analytics L2 totals."
            ),
            .init(
                field: .equity,
                label: "Eigen vermogen",
                amount: analytics.l2Totals.equity,
                derived: true,
                note: "Taken from bundle analytics L2 totals."
            ),
            .init(
                field: .liabilities,
                label: "Schulden",
                amount: analytics.l2Totals.liabilities,
                derived: true,
                note: "Taken from bundle analytics L2 totals."
            )
        ]

        var sections: [IBVOFOverview.Section] = []

        if !resultRows.isEmpty {
            sections.append(
                .init(
                    key: "result",
                    title: "Resultaat",
                    rows: resultRows
                )
            )
        }

        if !capitalRows.isEmpty {
            sections.append(
                .init(
                    key: "capital",
                    title: "Privé en kapitaal",
                    rows: capitalRows
                )
            )
        }

        sections.append(
            .init(
                key: "balance",
                title: "Balanssamenvatting",
                rows: balanceRows
            )
        )

        var summaries: [IBVOFOverview.Summary] = []

        if let winst {
            summaries.append(
                .init(
                    label: "Winstsaldo",
                    amount: winst
                )
            )
        }

        summaries.append(
            .init(
                label: "Balanscontrole (EV + schulden)",
                amount: analytics.l2Totals.equity + analytics.l2Totals.liabilities
            )
        )

        return .init(
            title: title,
            sections: sections,
            summaries: summaries
        )
    }
}
