import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var vatQuarterOracleFlow: TestFlow {
        TestFlow(
            "accounting-vat-quarter-oracle",
            tags: ["accounting", "vat", "filing", "conservation"]
        ) {
            Step("quarterly VAT comes from source postings and targeted corrections") {
                var calendar = Calendar(identifier: .iso8601)
                calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
                    calendar.date(from: DateComponents(
                        year: year, month: month, day: day
                    ))!
                }
                func node(
                    _ id: Int, _ code: String,
                    _ direction: Direction, _ isBalance: Bool
                ) throws -> RGSNode {
                    try RGSNode(
                        id: id, codes: RGSNodeCodes(code: code),
                        labels: RGSNodeLabels(short: code, long: code),
                        direction: direction, level: 1,
                        temporality: isBalance ? .instant : .duration,
                        side: isBalance ? .balance : .profitLoss
                    )
                }
                let chart = try CompiledChart(
                    name: "VAT unit fixture", version: ChartVersion(major: 3, minor: 8),
                    nodes: [
                        try node(1, "BLimBanRba", .debit, true),
                        try node(2, "WOmzNodOdh", .credit, false),
                        try node(3, "WBedAlkOal", .debit, false),
                        try node(4, "BSchBepBtwOla", .credit, true),
                        try node(5, "BSchBepBtwVoo", .debit, true),
                    ]
                )
                let entity = try EntityKey(
                    class: "audit", family: "vat",
                    alias: try EntityAlias.parse("fixture")
                )
                let bank = try AccountKey("BLimBanRba")
                let turnover = try AccountKey("WOmzNodOdh")
                let expense = try AccountKey("WBedAlkOal")
                let output = try AccountKey("BSchBepBtwOla")
                let deductible = try AccountKey("BSchBepBtwVoo")
                func line(_ account: AccountKey, _ direction: Direction, _ amount: Int) -> ResolvedLine {
                    ResolvedLine(
                        entity: entity, account: account,
                        direction: direction, amount: Money(integerLiteral: amount), adjustment: nil
                    )
                }
                func entry(
                    _ id: Int, _ date: Date, _ lines: [ResolvedLine],
                    _ vat: VATAnnotation? = nil
                ) -> ResolvedEntry {
                    ResolvedEntry(
                        id: id, date: .absolute(date), lines: lines,
                        details: nil, timezone: nil, metadata: [:],
                        transactionReferences: [], vat: vat
                    )
                }
                let q2 = VATPeriod(year: 2026, quarter: .q2)
                let entries: [ResolvedEntry] = [
                    entry(1, day(2026, 4, 15), [
                        line(bank, .debit, 1210),
                        line(turnover, .credit, 1000),
                        line(output, .credit, 210),
                    ]),
                    entry(2, day(2026, 5, 15), [
                        line(expense, .debit, 200),
                        line(deductible, .debit, 42),
                        line(bank, .credit, 242),
                    ]),
                    entry(3, day(2026, 7, 15), [
                        line(bank, .debit, 21),
                        line(output, .credit, 21),
                    ], VATAnnotation(kind: .correction, period: q2)),
                    entry(4, day(2026, 7, 20), [
                        line(bank, .debit, 33),
                        line(output, .credit, 33),
                    ]),
                ]
                for entry in entries { try entry.assertBalancing() }
                let report = try VATFilingBuilder.build(
                    resolvedEntries: entries, chart: chart,
                    window: PeriodWindow(
                        from: day(2026, 4, 1), to: day(2026, 6, 30).addingTimeInterval(86399),
                        timeZone: calendar.timeZone
                    ),
                    targetPeriod: q2, statusQuarter: nil,
                    balanceSheetNetPosition: nil, calendar: calendar
                )
                let totals = report.reconciliation
                try Expect.equal(totals.currentReturnRaw, Decimal(-189), "q2.source-vat-net")
                try Expect.equal(totals.currentPayable, Decimal(189), "q2.amount-payable")
                try Expect.equal(totals.currentReceivable, Decimal(0), "q2.amount-receivable")
                try Expect.equal(totals.unclassifiedDifference, Decimal(0), "q2.unclassified")
                try Expect.equal(
                    report.vatRows.filter { $0.family == .output }.reduce(into: Decimal(0)) { $0 += $1.rawVAT },
                    Decimal(-231), "q2.output-includes-earmarked-correction"
                )
                try Expect.equal(
                    report.vatRows.filter { $0.family == .deductible }.reduce(into: Decimal(0)) { $0 += $1.rawVAT },
                    Decimal(42), "q2.deductible"
                )
                try Expect.equal(
                    report.turnoverRows.reduce(into: Decimal(0)) { $0 += $1.amount },
                    Decimal(1000), "q2.turnover"
                )

                // Settled quarters leave nothing on the rows of the next return.
                func filing(
                    _ entries: [ResolvedEntry]
                ) throws -> VATFilingReport {
                    for entry in entries { try entry.assertBalancing() }
                    return try VATFilingBuilder.build(
                        resolvedEntries: entries, chart: chart,
                        window: PeriodWindow(
                            from: day(2026, 4, 1), to: day(2026, 6, 30).addingTimeInterval(86399),
                        timeZone: calendar.timeZone
                        ),
                        targetPeriod: q2, statusQuarter: nil,
                        balanceSheetNetPosition: nil, calendar: calendar
                    )
                }
                let q1 = VATPeriod(year: 2026, quarter: .q1)
                func quarters(settled: Int) -> [ResolvedEntry] {
                    [
                        entry(11, day(2026, 2, 1), [
                            line(bank, .debit, 12100), line(turnover, .credit, 10000), line(output, .credit, 2100),
                        ]),
                        entry(12, day(2026, 2, 2), [
                            line(expense, .debit, 2000), line(deductible, .debit, 420), line(bank, .credit, 2420),
                        ]),
                        entry(13, day(2026, 4, 30), [
                            line(output, .debit, settled), line(bank, .credit, settled),
                        ], VATAnnotation(kind: .settlement, period: q1)),
                        entry(14, day(2026, 5, 1), [
                            line(bank, .debit, 6000), line(turnover, .credit, 5000), line(output, .credit, 1000),
                        ]),
                        entry(15, day(2026, 5, 2), [
                            line(expense, .debit, 500), line(deductible, .debit, 100), line(bank, .credit, 600),
                        ]),
                    ]
                }
                func carried(
                    _ report: VATFilingReport
                ) -> [String: Decimal] {
                    Dictionary(
                        report.carryRows.map { ($0.code, $0.amount) },
                        uniquingKeysWith: +
                    )
                }
                try Expect.equal(carried(try filing(quarters(settled: 1680))), [:], "settled.no-carry")
                try Expect.equal(
                    carried(try filing(quarters(settled: 1679))),
                    ["BSchBepBtwOla": Decimal(-1)], "settled.rounding-stays-on-one-row"
                )
                // An overpayment is a balance to reclaim, not input VAT of the next return.
                let overpaid = try filing(quarters(settled: 1681)).carryRows
                try Expect.equal(overpaid.map(\.amount), [Decimal(1)], "settled.overpayment")
                try Expect.equal(overpaid.map(\.isFileableRubricCarry), [false], "settled.overpayment-is-no-rubric")

                // Q1 was paid 100 short; the Q2 payment of 900 + 100 covers both.
                let caughtUp = try VATFilingBuilder.build(
                    resolvedEntries: quarters(settled: 1580) + [
                        entry(16, day(2026, 7, 30), [
                            line(output, .debit, 1000), line(bank, .credit, 1000),
                        ], VATAnnotation(kind: .settlement, period: q2)),
                    ],
                    chart: chart,
                    window: PeriodWindow(
                        from: day(2026, 7, 1), to: day(2026, 9, 30).addingTimeInterval(86399),
                        timeZone: calendar.timeZone
                    ),
                    targetPeriod: VATPeriod(year: 2026, quarter: .q3), statusQuarter: nil,
                    balanceSheetNetPosition: nil, calendar: calendar
                )
                try Expect.equal(carried(caughtUp), [:], "settled.later-payment-covers-shortfall")
            }
        }
    }
}
