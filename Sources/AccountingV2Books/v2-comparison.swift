import Accounting
import AccountingCompiler
import AccountingV2
import Foundation

/// `ec` and `AccountingV2` side by side, per closed period: the balance sheet at the end of the period
/// (openings carried forward the way `ec` shows them) and the income statement over it, per RGS node.
public enum V2Comparison {
    public struct Difference: Sendable {
        public let code: String
        public let ec: Decimal
        public let v2: Decimal
    }

    public struct Report: Sendable {
        public let label: String
        public let differences: [Difference]
        public let compared: Int
    }

    /// Every whole year and quarter from the first entry through the last one that has ended.
    public static func closedPeriods(
        entries: [LinkedEntry],
        calendar: Calendar,
        now: Date = Date()
    ) -> [(label: String, start: Date, end: Date)] {
        guard let first = entries.map(\.date).min() else { return [] }
        var periods: [(String, Date, Date)] = []
        let firstYear = calendar.component(.year, from: first)
        let lastYear = calendar.component(.year, from: now)
        for year in firstYear...lastYear {
            for quarter in 0...4 {
                let start = calendar.date(from: DateComponents(year: year, month: quarter == 0 ? 1 : (quarter - 1) * 3 + 1, day: 1))!
                let end = calendar.date(byAdding: .month, value: quarter == 0 ? 12 : 3, to: start)!
                guard end <= now, end > first else { continue }
                periods.append((quarter == 0 ? "\(year)" : "\(year)Q\(quarter)", start, end))
            }
        }
        return periods
    }

    /// `ec` shows the period's profit, without booking it, as the result line (`WNerKapKap`) and in
    /// equity (`BEivKapOndAow`). Here v2's own closing assessment supplies that profit.
    public static func compare(
        _ books: V2Books,
        entity business: BusinessEntity = .vof,
        periods: [(label: String, start: Date, end: Date)],
        calendar: Calendar,
        tolerance: Decimal = Decimal(string: "0.005")!
    ) throws -> [Report] {
        let nodes = try books.source.chart.ensuringIndex(enrichNodes: true, strict: false).nodes

        return try periods.map { period in
            let bundle = try NativeBundleBuilder.buildPeriodBundle(
                source: books.source,
                kind: .custom,
                window: PeriodWindow(from: period.start, to: period.end.addingTimeInterval(-1), timeZone: calendar.timeZone),
                cut: AssembleCut(target: .L5, omitZerosBeyondLevel1: false),
                omslag: .ignore,
                calendar: calendar
            )
            let span = try AccountingV2.Period(.init(ledger: books.ledger, start: period.start, end: period.end))
            let compilation = try AccountingV2.Compilation(.init(
                composition: AccountingV2.Composition(.init(selection: .recorded(span))),
                opening: .carryforward
            ))

            let targets = business.autoCloseTargets()
            let closing = try AccountingV2.Closing().evaluate(.init(
                period: span,
                equityAccount: AccountingV2.Account.Reference(targets.retainedEarningsCode)
            ))
            // Debit positive: a profit is a credit in equity and a debit on the result line.
            let result = closing.assessment.revenue + closing.assessment.expenses
            var presented: [String: Decimal] = [:]
            func present(_ code: String, _ amount: Decimal) {
                var current: String? = code
                while let node = current {
                    presented[node, default: 0] += amount
                    current = books.chart.parent(of: try! AccountingV2.Account.Reference(node))?.code
                }
            }
            present(targets.retainedEarningsCode, result)
            present(targets.netIncomeCode, -result)

            var differences: [Difference] = []
            for node in nodes {
                let reference = try AccountingV2.Account.Reference(node.codes.code)
                let v2 = (node.codes.code.hasPrefix("W")
                    ? span.movements.amount(for: reference)?.total
                    : compilation.amount(for: reference)?.total) ?? 0
                let v2Presented = v2 + (presented[node.codes.code] ?? 0)
                let ec = bundle.totalsById[node.id] ?? 0
                if (ec - v2Presented).magnitude > tolerance {
                    differences.append(.init(code: node.codes.code, ec: ec, v2: v2Presented))
                }
            }
            return Report(label: period.label, differences: differences, compared: nodes.count)
        }
    }
}
