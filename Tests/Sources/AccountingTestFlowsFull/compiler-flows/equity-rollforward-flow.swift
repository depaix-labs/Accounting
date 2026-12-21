import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// Expected values are calculated by hand in Fixtures/equity-rollforward/README.md.
    static var equityRollforwardFlow: TestFlow {
        TestFlow(
            "accounting-equity-rollforward",
            tags: ["accounting", "equity", "period", "conservation"]
        ) {
            Step("month, quarter and year close on the balance sheet") {
                let project = try TemporaryProject(fixture: "equity-rollforward")
                defer { project.remove() }

                let driver = try await project.compile()
                let settings = try EntryCompilerSettingsLoader.load(from: project.root, trace: false)
                let calendar = periodCalendar(timeZone: TimeZone(identifier: "Europe/Amsterdam")!)
                let end = calendar.date(from: DateComponents(year: 2025, month: 3, day: 31))!

                let source = try PeriodSource(driver)
                let cut = AssembleCut(
                    target: .L3,
                    includeCodes: [],
                    includeIntermediates: true,
                    omitZerosBeyondLevel1: true
                )

                func rollforward(
                    _ kind: PeriodKind,
                    through end: Date = end
                ) throws -> [PeriodRollforward] {
                    try OwnerEquity.Rollforward.global_rollforward(
                        history: OwnerEquity.Rollforward.history_from_inception(
                            entries: driver.entries,
                            endAsOf: end,
                            kind: kind,
                            calendar: calendar,
                            settings: settings,
                            assemble: {
                                try NativeBundleBuilder.buildPeriodBundle(
                                    source: source,
                                    kind: kind,
                                    window: $0,
                                    cut: cut,
                                    omslag: .apply,
                                    calendar: calendar
                                )
                            }
                        ),
                        chart: source.chart,
                        entities: driver.entities,
                        cfg: .init()
                    )
                }

                func total(
                    _ values: [Int: Decimal]
                ) -> Decimal {
                    values.values.reduce(0, +)
                }

                let months = try rollforward(.month)
                try Expect.equal(months.map { total($0.endByOwner) }, [1000, 1250, 780], "month.closing")
                try Expect.equal(months.map(\.closingTotal), [1000, 1250, 780], "month.balance-sheet")
                try Expect.equal(months.map { $0.deltas.values.reduce(0) { $0 + $1.stort } }, [1000, -150, 0], "month.contributions")
                try Expect.equal(months.map { $0.deltas.values.reduce(0) { $0 + $1.onttrek } }, [0, 0, -30], "month.drawings")
                try Expect.equal(months.map(\.niTotal), [0, 400, -500], "month.profit")

                let owners = Dictionary(
                    uniqueKeysWithValues: driver.entities.idIndex.map { ($0.key.alias.string, $0.value) }
                )

                for (kind, periods) in [
                    ("month", months),
                    ("quarter", try rollforward(.quarter)),
                    ("year", try rollforward(.year)),
                ] {
                    guard let last = periods.last,
                          let alfa = owners["alfa"],
                          let bravo = owners["bravo"] else {
                        try Expect.true(false, "\(kind).periods-and-owners-exist")
                        continue
                    }

                    try Expect.equal(last.closingTotal, 780, "\(kind).balance-sheet")
                    try Expect.equal(last.endByOwner[alfa], 800, "\(kind).alfa")
                    try Expect.equal(last.endByOwner[bravo], -20, "\(kind).bravo")
                }

                // To-date stops at the day: February's reversal is in, its revenue isn't yet.
                let midFebruary = calendar.date(from: DateComponents(year: 2025, month: 2, day: 15))!
                try Expect.equal(
                    try rollforward(.month, through: midFebruary).map { total($0.endByOwner) },
                    [1000, 850],
                    "month.to-date"
                )

                do {
                    _ = try rollforward(.custom)
                    try Expect.true(false, "custom.must-throw")
                } catch EquityHistoryError.customRange {}

                // A custom range over February and March reports exactly those months.
                let period = try PeriodSlicer.resolve(
                    shape: .init(kind: .custom),
                    anchor: nil,
                    customFrom: "2025-02-01",
                    customTo: "2025-03-31",
                    timeZone: calendar.timeZone
                )
                let custom = try NativeOutputBuilder.buildPeriodOutput(
                    result: driver,
                    period: period,
                    cut: cut,
                    omslag: .apply,
                    calendar: calendar
                )
                try Expect.equal(custom.assembled.current.range, period.windows.window, "custom.range")
                try Expect.equal(
                    custom.assembled.current.bundle.income.first { $0.id == source.chart.index?.byIdentifier["WNerKap"] }?.amount,
                    -100,
                    "custom.profit"
                )
            }

            Step("a reallocation stays divided after it ends") {
                let project = try TemporaryProject(fixture: "equity-reallocation")
                defer { project.remove() }

                let driver = try await project.compile()
                let source = try PeriodSource(driver)
                let calendar = periodCalendar(timeZone: TimeZone(identifier: "Europe/Amsterdam")!)
                let names = ownerNameMap(driver.entities)

                let months = try OwnerEquity.Rollforward.global_rollforward(
                    history: OwnerEquity.Rollforward.history_from_inception(
                        entries: driver.entries,
                        endAsOf: calendar.date(from: DateComponents(year: 2025, month: 3, day: 31))!,
                        kind: .month,
                        calendar: calendar,
                        settings: EntryCompilerSettingsLoader.load(from: project.root, trace: false),
                        assemble: {
                            try NativeBundleBuilder.buildPeriodBundle(
                                source: source,
                                kind: .month,
                                window: $0,
                                cut: AssembleCut(
                                    target: .L3,
                                    includeCodes: [],
                                    includeIntermediates: true,
                                    omitZerosBeyondLevel1: true
                                ),
                                omslag: .apply,
                                calendar: calendar
                            )
                        }
                    ),
                    chart: source.chart,
                    entities: driver.entities,
                    cfg: .init()
                )

                let closing = try months.map { month in
                    Dictionary(
                        uniqueKeysWithValues: try buildEffectiveEquityAllocation(
                            rows: month,
                            entities: driver.entities,
                            names: names
                        ).nodes.map { ($0.ownerName, $0.primary.end) }
                    )
                }

                try Expect.equal(closing.map { $0["Alfa"] }, [500, 350, 400], "reallocation.alfa")
                try Expect.equal(closing.map { $0["Bravo"] }, [500, 350, 400], "reallocation.bravo")
                try Expect.equal(closing.map { $0["Shared"] ?? 0 }, [0, 0, 0], "reallocation.shared-is-always-divided")
            }
        }
    }
}
