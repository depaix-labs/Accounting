import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// Expected values are published by OpenStax; source and mapping in Fixtures/printing-plus/README.md.
    static var printingPlusFlow: TestFlow {
        TestFlow(
            "accounting-printing-plus",
            tags: ["accounting", "period", "trial-balance", "published"]
        ) {
            Step("a published example gives its published trial balances and statements") {
                let project = try TemporaryProject(fixture: "printing-plus")
                defer { project.remove() }

                let driver = try await project.compile()
                let source = try PeriodSource(driver)
                let calendar = periodCalendar(timeZone: TimeZone(identifier: "Europe/Amsterdam")!)

                func january(
                    through day: Int
                ) throws -> StatementBundle {
                    try NativeBundleBuilder.buildPeriodBundle(
                        source: source,
                        kind: .month,
                        window: PeriodSlicer.resolve(
                            shape: .init(kind: .month, rangeToDate: true),
                            anchor: calendar.date(from: DateComponents(year: 2019, month: 1, day: day))!,
                            calendar: calendar
                        ).window,
                        cut: AssembleCut(target: .L5),
                        omslag: .ignore,
                        calendar: calendar
                    )
                }

                func amount(
                    _ code: String,
                    in bundle: StatementBundle
                ) throws -> Decimal {
                    guard let id = source.chart.index?.byIdentifier[code] else {
                        throw AutoCloseError.codeNotFound(code)
                    }
                    return bundle.totalsById[id] ?? 0
                }

                // Debit balances are positive, credit balances negative.
                func expect(
                    _ bundle: StatementBundle,
                    _ name: String,
                    perSide: Decimal,
                    _ expected: [(String, Decimal)]
                ) throws {
                    var debit = Decimal.zero
                    var credit = Decimal.zero

                    for (code, balance) in expected {
                        let actual = try amount(code, in: bundle)
                        try Expect.equal(actual, balance, "\(name).\(code)")

                        if actual > 0 {
                            debit += actual
                        } else {
                            credit -= actual
                        }
                    }

                    try Expect.equal(debit, perSide, "\(name).total-debit")
                    try Expect.equal(credit, perSide, "\(name).total-credit")
                }

                try expect(try january(through: 30), "unadjusted", perSide: 34000, [
                    ("BLimBanRba", 24800), ("BVorDebHad", 1200), ("BVorOvaTor", 0), ("BVorOvaVok", 500),
                    ("BMvaBeiVvpIna", 3500), ("BMvaBeiCaeAfs", 0),
                    ("BSchCreHac", -500), ("BSchSalNet", 0), ("BSchCreVbk", -4000),
                    ("BEivKapPrsPsk", -20000), ("BEivKapProPok", 100),
                    ("WOmzNodOdh", -9500), ("WFbeRlmAre", 0),
                    ("WBedKanKan", 0), ("WAfsAmvBei", 0), ("WPerLesLon", 3600), ("WBedHuiGwe", 300),
                ])

                let adjusted = try january(through: 31)
                try expect(adjusted, "adjusted", perSide: 35715, [
                    ("BLimBanRba", 24800), ("BVorDebHad", 1200), ("BVorOvaTor", 140), ("BVorOvaVok", 400),
                    ("BMvaBeiVvpIna", 3500), ("BMvaBeiCaeAfs", -75),
                    ("BSchCreHac", -500), ("BSchSalNet", -1500), ("BSchCreVbk", -3400),
                    ("BEivKapPrsPsk", -20000), ("BEivKapProPok", 100),
                    ("WOmzNodOdh", -10100), ("WFbeRlmAre", -140),
                    ("WBedKanKan", 100), ("WAfsAmvBei", 75), ("WPerLesLon", 5100), ("WBedHuiGwe", 300),
                ])

                try Expect.equal(adjusted.autoCloseAudit?.ni, -4665, "net-income")

                let assets = try ["BMva", "BVor", "BLim"].reduce(Decimal.zero) {
                    $0 + (try amount($1, in: adjusted))
                }
                let financing = try ["BEiv", "BSch"].reduce(Decimal.zero) {
                    $0 + (try amount($1, in: adjusted))
                }
                try Expect.equal(assets, 29965, "total-assets")
                try Expect.equal(financing, -29965, "total-liabilities-and-equity")
            }
        }
    }
}
