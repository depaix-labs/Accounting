import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// Expected values are published by the Belastingdienst; see scenarios/asset-sale/README.md.
    static var exampleAssetDisposalFlow: TestFlow {
        TestFlow("accounting-example-asset-disposal", tags: ["accounting", "example", "assets", "depreciation", "published"]) {
            let timeZone = TimeZone(identifier: "Europe/Amsterdam")!
            let calendar = periodCalendar(timeZone: timeZone)
            let sales = "entries/2026/1/1/machines.ec"
            let machines = "config/entities/objects/usable/machines.ec"

            /// The example with the four sales.
            @Sendable func project() throws -> TemporaryProject {
                let project = try TemporaryProject(fixture: "accounting-example")
                let scenario = URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .appendingPathComponent("Fixtures/accounting-example/scenarios/asset-sale")

                for file in [machines, "entries/2014/1/1/machines.ec", "entries/2018/1/1/machines.ec", sales] {
                    let target = project.root.appendingPathComponent(file)
                    try FileManager.default.createDirectory(
                        at: target.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try FileManager.default.copyItem(at: scenario.appendingPathComponent(file), to: target)
                }
                return project
            }

            @Sendable func change(
                _ project: TemporaryProject,
                _ file: String,
                _ old: String,
                _ new: String
            ) throws {
                let url = project.root.appendingPathComponent(file)
                let text = try String(contentsOf: url, encoding: .utf8)
                try Expect.contains(text, old, "change.\(file)")
                try text.replacingOccurrences(of: old, with: new).write(to: url, atomically: true, encoding: .utf8)
            }

            @Sendable func write(
                _ project: TemporaryProject,
                _ mode: DepreciationWriteMode = .append
            ) async throws -> DepreciationWritePlan {
                let plan = try DepreciationWriter.plan(
                    try await project.compile(),
                    project: EntryCompilerProject(root: project.root),
                    months: .all,
                    mode: mode,
                    tolerance: 0,
                    calendar: calendar
                )
                try plan.apply()
                return plan
            }

            @Sendable func validate(
                _ project: TemporaryProject
            ) async throws -> [String: AssetValidationRow] {
                let report = try AssetViews.AssetValidationBuilder.build(
                    result: try await project.compile(),
                    timeZone: timeZone
                )
                return Dictionary(
                    uniqueKeysWithValues: report.rows.compactMap { row in
                        let name = row.entityKey.identifier(displaying: .fullchain)
                        return name.contains("demo_machines")
                            ? (String(name.split(separator: "#").last ?? ""), row)
                            : nil
                    }
                )
            }

            @Sendable func messages(
                _ rows: [String: AssetValidationRow],
                _ unit: String
            ) -> String {
                rows[unit]?.issues.map(\.message).joined(separator: "; ") ?? "no such asset"
            }

            return [
                Step("written depreciation and four sales give the published results") {
                    let project = try project()
                    defer { project.remove() }

                    // Without the depreciation, the entries remove more than was written off.
                    try Expect.contains(
                        messages(try await validate(project), "gain_early"),
                        "left on the balance sheet",
                        "sale.depreciation-missing"
                    )

                    _ = try await write(project)
                    try Expect.isEmpty(try await write(project).months, "sale.nothing-left-to-write")

                    let rows = try await validate(project)
                    let expected: [(String, Decimal, Decimal, Decimal)] = [
                        ("gain_early", 10000, 11500, 1500),
                        ("loss_early", 10000, 7500, -2500),
                        ("gain_late", 5000, 7000, 2000),
                        ("loss_late", 5000, 3500, -1500),
                    ]
                    for (unit, bookValue, price, result) in expected {
                        try Expect.equal(messages(rows, unit), "", "\(unit).issues")
                        try Expect.equal(rows[unit]?.disposal?.bookValue, bookValue, "\(unit).book-value")
                        try Expect.equal(rows[unit]?.disposal?.proceeds, price, "\(unit).price")
                        try Expect.equal(rows[unit]?.disposal?.result, result, "\(unit).result")
                    }

                    // The ledger itself: 8 or 10 years of 2,500 each, and nothing from January 2026.
                    let written = try await project.compile().linked.filter {
                        $0.details?.contains("Auto-generated") == true
                            && $0.lines.contains { $0.entity.identifier(displaying: .fullchain).contains("demo_machines") }
                    }
                    let total = written.flatMap(\.lines)
                        .filter { $0.direction == .debit }
                        .reduce(Decimal.zero) { $0 + $1.amount.value }
                    try Expect.equal(total, 90000, "written.total")
                    try Expect.true(
                        written.allSatisfy { calendar.component(.year, from: $0.date) < 2026 },
                        "written.nothing-after-the-sale"
                    )
                },

                Step("a sold asset leaves the overview, and the cost agrees with the ledger") {
                    let project = try project()
                    defer { project.remove() }
                    _ = try await write(project)
                    let compiled = try await project.compile()

                    func year(_ year: Int) throws -> (AssetsOverview, AssetFilingReconciliationReport) {
                        let shape = PeriodShape(kind: .year)
                        let anchor = calendar.date(from: DateComponents(year: year, month: 12, day: 31))!
                        let windows = PeriodSlicer.resolve(shape: shape, anchor: anchor, calendar: calendar)
                        let overview = try AssetViews.AssetsOverviewBuilder.build(
                            result: compiled,
                            period: windows.window,
                            calendar: calendar
                        )
                        let native = try NativeOutputBuilder.buildWindowOutput(
                            result: compiled,
                            windows: windows,
                            anchor: anchor,
                            shape: shape,
                            cut: AssembleCut(target: .L5),
                            omslag: .apply,
                            entity: .vof,
                            calendar: calendar
                        )
                        return (
                            overview,
                            AssetViews.AssetFilingReconciliationBuilder.build(
                                overview: overview,
                                chart: native.chart,
                                bundle: native.bundle
                            )
                        )
                    }

                    func check(_ year: Int, opening: Decimal, closing: Decimal, cost: Decimal, _ report: (AssetsOverview, AssetFilingReconciliationReport)) throws {
                        let totals = report.0.groups.first { $0.section == .tangibleFixedAssets }?.totals
                        try Expect.equal(totals?.openingCarryingAmount, opening, "\(year).opening")
                        try Expect.equal(totals?.closingCarryingAmount, closing, "\(year).closing")
                        let row = report.1.rows.first {
                            $0.section == .tangibleFixedAssets && $0.metric == .closingGrossCost
                        }
                        try Expect.equal(row?.projected, cost, "\(year).cost")
                        try Expect.equal(row?.ledger, cost, "\(year).cost-in-the-ledger")
                    }

                    try check(2025, opening: 35000, closing: 30000, cost: 120000, try year(2025))
                    try check(2026, opening: 30000, closing: 0, cost: 0, try year(2026))
                },

                Step("replacing removes the depreciation that was written after a sale") {
                    let project = try project()
                    defer { project.remove() }

                    // Written before the sale was known: January to September as well.
                    let kept = try String(contentsOf: project.root.appendingPathComponent(machines), encoding: .utf8)
                    try change(project, machines, "year = 2026; month = 1; day = 20", "year = 2026; month = 10; day = 1")
                    _ = try await write(project)
                    try kept.write(to: project.root.appendingPathComponent(machines), atomically: true, encoding: .utf8)

                    try Expect.contains(messages(try await validate(project), "gain_early"), "left on the balance sheet", "late.found")

                    let compiled = try await project.compile()
                    let audit = try DepreciationAuditRunner.run(
                        entities: compiled.entities,
                        accounts: compiled.accounts,
                        linkedEntries: compiled.linked,
                        options: .init(calendar: calendar)
                    )
                    let late = audit.failures.filter { $0.entity.identifier(displaying: .fullchain).contains("gain_early") }
                    try Expect.true(!late.isEmpty, "late.in-the-audit")
                    try Expect.true(late.allSatisfy { $0.expected == 0 && $0.actual > 0 }, "late.only-surplus")

                    _ = try await write(project, .replace)
                    try Expect.equal(messages(try await validate(project), "gain_early"), "", "late.gone")
                },

                Step("the configuration and the entry have to agree") {
                    let project = try project()
                    defer { project.remove() }
                    _ = try await write(project)

                    let entries = try String(contentsOf: project.root.appendingPathComponent(sales), encoding: .utf8)
                    let config = try String(contentsOf: project.root.appendingPathComponent(machines), encoding: .utf8)

                    func finds(_ file: String, _ old: String, _ new: String, _ message: String) async throws {
                        try change(project, file, old, new)
                        try Expect.contains(messages(try await validate(project), "gain_early"), message, "finds.\(message)")
                        try entries.write(to: project.root.appendingPathComponent(sales), atomically: true, encoding: .utf8)
                        try config.write(to: project.root.appendingPathComponent(machines), atomically: true, encoding: .utf8)
                    }

                    try await finds(machines, "entry = 9980", "entry = 888888", "doesn't exist")
                    try await finds(machines, "entry = 9980", "entry = 9981", "the profile links entry 9981")
                    try await finds(sales, "date = 2026-01-20", "date = 2026-01-21", "another date")
                    try await finds(sales, "in (WAfsRvmBei)", "in (WOmzNodOdh)", "books a result on WOmzNodOdh")
                    try await finds(sales, "in (BMvaBeiVvpDes) { credit = 30000.00 }", "in (BMvaBeiVvpDes) { credit = 29000.00 }\n    for (audit_bank) in (BLimBanRba) { credit = 1000.00 }", "removes a cost of 29000")

                    let start = config.range(of: "            disposal {")!
                    let end = config.range(of: "            }\n", range: start.upperBound..<config.endIndex)!
                    try await finds(machines, String(config[start.lowerBound..<end.upperBound]), "", "the profile has none")

                    try change(project, machines, "                result = WAfsRvmBei\n", "")
                    do {
                        _ = try await project.compile()
                        try Expect.true(false, "disposal.result-is-required")
                    } catch {
                        try Expect.contains("\(error)", "result", "disposal.names-the-missing-part")
                    }
                },
            ]
        }
    }
}
