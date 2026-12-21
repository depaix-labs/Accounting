import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// Expected values are calculated by hand in Fixtures/opening-balances/README.md.
    static var openingBalancesFlow: TestFlow {
        TestFlow(
            "accounting-opening-balances",
            tags: ["accounting", "period", "opening", "auto-close"]
        ) {
            Step("a year opens on the right accounts and closes its profit per owner") {
                let project = try TemporaryProject(fixture: "opening-balances")
                defer { project.remove() }

                let driver = try await project.compile()
                let source = try PeriodSource(driver)
                let calendar = periodCalendar(timeZone: TimeZone(identifier: "Europe/Amsterdam")!)
                let cut = AssembleCut(target: .L5)

                func id(
                    _ code: String
                ) throws -> Int {
                    guard let id = source.chart.index?.byIdentifier[code] else {
                        throw AutoCloseError.codeNotFound(code)
                    }
                    return id
                }

                func year(
                    _ year: Int
                ) throws -> StatementBundle {
                    try NativeBundleBuilder.buildPeriodBundle(
                        source: source,
                        kind: .year,
                        window: PeriodSlicer.resolve(
                            shape: .init(kind: .year),
                            anchor: calendar.date(from: DateComponents(year: year, month: 6, day: 1))!,
                            calendar: calendar
                        ).window,
                        cut: cut,
                        omslag: .ignore,
                        calendar: calendar
                    )
                }

                // Ledger amounts: assets are positive, equity is negative.
                func expect(
                    _ bundle: StatementBundle,
                    _ name: String,
                    _ expected: [(String, Decimal)]
                ) throws {
                    for (code, amount) in expected {
                        try Expect.equal(bundle.totalsById[try id(code)] ?? 0, amount, "\(name).\(code)")
                    }
                }

                let first = try year(2024)
                try expect(first, "2024", [
                    ("BLimBanRba", 800), ("BVorDebHad", 1000),
                    ("BMvaBeiVvpBeg", 0), ("BMvaBeiVvpIna", 1200), ("BMvaBei", 960),
                    ("BEivKapOndBeg", 0), ("BEivKapPrsPsk", -2000), ("BEivKapOndAow", -760), ("BEiv", -2760),
                ])

                let second = try year(2025)
                try expect(second, "2025", [
                    ("BLimBanRba", 1700), ("BVorDebHad", 600),
                    ("BMvaBeiVvpBeg", 1200), ("BMvaBeiVvpIna", 0),
                    ("BMvaBeiCaeBeg", -240), ("BMvaBeiCaeAfs", -240), ("BMvaBei", 720),
                    ("BEivKapOndBeg", -2760), ("BEivKapPrsPsk", 0), ("BEivKapOndAow", -260), ("BEiv", -3020),
                ])
                try Expect.equal(second.autoCloseAudit?.disposition, .applied, "2025.auto-close")
                try Expect.equal(second.autoCloseAudit?.ni, -260, "2025.profit")

                let owners = Dictionary(
                    uniqueKeysWithValues: driver.entities.idIndex.map { ($0.key.alias.string, $0.value) }
                )

                func equity(
                    _ bundle: StatementBundle
                ) throws -> [String: Decimal] {
                    let perOwner = bundle.entity?.byAccount[try id("BEiv")] ?? [:]
                    return owners.compactMapValues { perOwner[$0] }
                }

                try Expect.equal(try equity(first), ["alfa": -2456, "bravo": -304], "2024.equity-per-owner")
                try Expect.equal(try equity(second), ["alfa": -2612, "bravo": -408], "2025.equity-per-owner")
                try Expect.equal(second.entity?.byAccount[try id("BEiv")]?[nil] ?? 0, 0, "2025.nothing-unassigned")

                // All history at once ends on the same balance sheet as the last year.
                let whole = try NativeOutputBuilder.buildCompileOutput(
                    result: driver,
                    cut: cut,
                    omslag: .ignore
                ).bundle
                for code in ["BLim", "BVor", "BMva", "BEiv"] {
                    try Expect.equal(
                        whole.totalsById[try id(code)] ?? 0,
                        second.totalsById[try id(code)] ?? 0,
                        "compile-equals-last-year.\(code)"
                    )
                }

                // Auto-close is presentation only: the entries stay as they were written.
                try Expect.equal(source.result.resolved.count, 7, "entries.none-added")
                try Expect.true(
                    source.result.resolved.allSatisfy { entry in
                        entry.lines.allSatisfy { $0.account.code != "BEivKapOndAow" }
                    },
                    "entries.no-closing-entry"
                )
            }
        }
    }
}
