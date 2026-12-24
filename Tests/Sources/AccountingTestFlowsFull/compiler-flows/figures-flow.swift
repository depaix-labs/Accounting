import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var figuresFlow: TestFlow {
        TestFlow("accounting-figures", tags: ["accounting", "figures", "issues"]) {
            let calendar = periodCalendar(timeZone: TimeZone(identifier: "Europe/Amsterdam")!)

            /// `fixture` with these records, compiled.
            @Sendable func compile(
                _ fixture: String,
                issues: String = "",
                changes: String = "",
                entries: String = "",
                assets: String = "",
                cameraCategory: String? = nil
            ) async throws -> EntryCompileDriver.Result {
                let project = try TemporaryProject(fixture: fixture)
                defer { project.remove() }

                if let cameraCategory {
                    let file = project.root.appendingPathComponent("config/entities/objects/usable/equipment.ec")
                    let source = try String(contentsOf: file, encoding: .utf8)
                    let details = "details { Synthetic camera fixture; not a real asset. }"
                    try Expect.contains(source, details, "camera.details")
                    try source
                        .replacingOccurrences(of: details, with: "\(details); metadata { asset_category = \(cameraCategory) }")
                        .write(to: file, atomically: true, encoding: .utf8)
                }

                for (name, source) in [("issues", issues), ("changes", changes), ("entries/extra", entries), ("config/entities/objects/usable", assets)] where !source.isEmpty {
                    let folder = project.root.appendingPathComponent(name)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try source.write(to: folder.appendingPathComponent("1.ec"), atomically: true, encoding: .utf8)
                }
                return try await project.compile()
            }

            @Sendable func issue(
                _ check: String,
                kind: String = "discrepancy"
            ) -> String {
                "issue { id = 1; date = 2026-01-01; kind = \(kind); details { They differ. }; check { \(check) } }"
            }

            /// The published net income is 4,665.
            @Sendable func profit(
                stated: String,
                difference: String
            ) -> String {
                issue("figure = net_profit; period { year = 2019; month = 1 }; against { source = \"a return\"; amount = \(stated) }; difference = \(difference)")
            }

            @Sendable func change(
                _ kind: String
            ) -> String {
                "change { id = 1; date = 2026-01-02; kind = \(kind); details { Done. }; resolves { issue 1 } }"
            }

            @Sendable func refuses(
                _ issue: String,
                message: String
            ) async throws {
                do {
                    _ = try await compile("printing-plus", issues: issue)
                } catch {
                    try Expect.contains("\(error) \(error.localizedDescription)", message, "refuses.\(message)")
                    return
                }
                try Expect.true(false, "refuses.\(message)")
            }

            return [
                Step("a published example gives its published figures") {
                    var figures = try Figures(try await compile("printing-plus"), calendar: calendar)
                    let january = FigurePeriod("2019-01")!
                    let expected: [(Figure, Decimal)] = [
                        (.netTurnover, 10100), (.costOfRevenue, 0), (.grossProfit, 10100),
                        (.depreciationExpenses, 75), (.netProfit, 4665),
                        (.privateContributions, 20000), (.privateWithdrawals, 100),
                        (.assets, 29965),
                        (.fixedAssetBookValue, 3425), (.fixedAssetInvestments, 3500),
                    ]
                    for (figure, amount) in expected {
                        try Expect.equal(try figures.value(figure, in: january), amount, "published.\(figure.rawValue)")
                    }
                    try Expect.equal(
                        try figures.value(.equity, in: january) + figures.value(.liabilities, in: january),
                        29965,
                        "published.equity-and-liabilities"
                    )
                    try Expect.equal(try figures.value(.netProfit, in: FigurePeriod("2019Q1")!), 4665, "published.quarter")
                    try Expect.equal(try figures.value(.netProfit, in: FigurePeriod("2019")!), 4665, "published.year")
                },

                Step("a period is written one way") {
                    try Expect.equal(["2023", "2025Q3", "2023-06"].compactMap { FigurePeriod($0)?.description }, ["2023", "2025Q3", "2023-06"], "period.written")
                    try Expect.isEmpty(["2025Q5", "2025-13", "2025-6", "25", "2025Q0"].compactMap { FigurePeriod($0) }, "period.refused")
                },

                Step("a check says what became of the difference") {
                    let cases: [(stated: String, difference: String, state: FigureCheckResult.State, problem: Bool)] = [
                        ("4600", "65", .unchanged, false),
                        ("4600", "70.50", .smaller, false),
                        ("4600", "60", .larger, true),
                        ("4600", "-65", .reversed, true),
                        ("4,700.00", "-35", .unchanged, false),
                        ("-35", "4700", .unchanged, false),
                        ("4665", "5", .gone, false),
                    ]
                    for (stated, difference, state, problem) in cases {
                        let result = try await compile("printing-plus", issues: profit(stated: stated, difference: difference))
                        let check = try IssueChecker.run(result, calendar: calendar)[0]
                        try Expect.equal(check.results[0].state, state, "state.\(stated).\(difference)")
                        try Expect.equal(check.isProblem, problem, "problem.\(stated).\(difference)")
                        try Expect.equal(check.canBeResolved, state == .gone, "resolvable.\(stated).\(difference)")
                    }
                },

                Step("a corrected difference has to stay away; a decision can leave it") {
                    let differs = profit(stated: "4600", difference: "65")
                    let back = try IssueChecker.run(try await compile("printing-plus", issues: differs, changes: change("correction")), calendar: calendar)
                    try Expect.true(back[0].isProblem, "back.problem")
                    try Expect.contains(IssueCheckPrinter.renderText(back), "resolved by change 1, but the difference is back", "back.print")

                    let accepted = try IssueChecker.run(try await compile("printing-plus", issues: differs, changes: change("decision")), calendar: calendar)
                    try Expect.false(accepted[0].isProblem, "accepted.problem")
                    try Expect.equal(IssueCheckPrinter.renderText(accepted), "No open issues.", "accepted.print")
                },

                Step("the ledger is compared with the calculation of the assets") {
                    // Bought for 3,500 and written off by 75, without an asset in the configuration.
                    let result = try await compile(
                        "printing-plus",
                        issues: issue("figure = fixed_asset_book_value; period { year = 2019 }; against = calculation; difference = 3425")
                    )
                    let check = try IssueChecker.run(result, calendar: calendar)[0]
                    try Expect.equal(check.results[0].other, 0, "calculation.none")
                    try Expect.equal(check.results[0].state, .unchanged, "calculation.state")

                    // The camera: 1,200 with 20% left after 4 years is 20 a month, from April.
                    var figures = try Figures(
                        try await compile("accounting-example", cameraCategory: "other_tangible_fixed_assets"),
                        calendar: calendar
                    )
                    try Expect.equal(try figures.calculation(of: .fixedAssetDepreciation, in: FigurePeriod("2026-04")!), 20, "calculation.month")
                    try Expect.equal(try figures.calculation(of: .fixedAssetDepreciation, in: FigurePeriod("2026")!), 180, "calculation.year")
                    try Expect.equal(try figures.calculation(of: .fixedAssetBookValue, in: FigurePeriod("2026")!), 1020, "calculation.book-value")

                    // Without a category the report has no line for it, so the calculation would be incomplete.
                    var incomplete = try Figures(try await compile("accounting-example"), calendar: calendar)
                    do {
                        _ = try incomplete.calculation(of: .fixedAssetBookValue, in: FigurePeriod("2026")!)
                        try Expect.true(false, "calculation.unclassified")
                    } catch FigureError.unclassified(let assets) {
                        try Expect.equal(assets, ["objects.usable.demo_equipment#camera"], "calculation.unclassified")
                    }
                },

                // Calculated by hand; the shared part is divided 50/50, see Fixtures/equity-reallocation/README.md.
                Step("the owners get their part, also when their shares change") {
                    var figures = try Figures(try await compile("equity-reallocation"), calendar: calendar)
                    let names = figures.owners(in: FigurePeriod("2025Q1")!).map { $0.alias.string }
                    try Expect.equal(names, ["alfa", "bravo"], "owners.without-the-shared-part")

                    let expected: [(period: String, profit: Decimal, withdrawals: Decimal, equity: Decimal)] = [
                        ("2025-01", 500, 0, 500),
                        ("2025-02", 0, 150, 350),
                        ("2025-03", 50, 0, 400),
                        ("2025Q1", 550, 150, 400),
                        ("2025", 550, 150, 400),
                    ]
                    for (written, profit, withdrawals, equity) in expected {
                        let period = FigurePeriod(written)!
                        for owner in figures.owners(in: period) {
                            try Expect.equal(try figures.value(.netProfit, of: owner, in: period), profit, "owners.\(written).profit")
                            try Expect.equal(try figures.value(.privateWithdrawals, of: owner, in: period), withdrawals, "owners.\(written).withdrawals")
                            try Expect.equal(try figures.value(.equity, of: owner, in: period), equity, "owners.\(written).equity")
                        }
                        try Expect.equal(try figures.value(.netProfit, in: period), profit * 2, "business.\(written).profit")
                        try Expect.equal(try figures.value(.privateWithdrawals, in: period), withdrawals * 2, "business.\(written).withdrawals")
                        try Expect.equal(try figures.value(.equity, in: period), equity * 2, "business.\(written).equity")
                    }

                    let before = FigurePeriod("2024")!
                    for owner in figures.owners(in: before) {
                        try Expect.equal(try figures.value(.equity, of: owner, in: before), 0, "owners.before-the-first-entry")
                    }
                },

                Step("every kind of withdrawal counts, and one without an owner is refused") {
                    @Sendable func withdrawal(_ entity: String, _ account: String) -> String {
                        """
                        entry {
                            id = 4
                            date = 2025-03-20
                            sort regular
                            for (\(entity)) in (\(account)) { debit = 40.00 }
                            for (audit_bank) in (BLimBanRba) { credit = 40.00 }
                        }
                        """
                    }
                    let march = FigurePeriod("2025-03")!

                    // Private use of a business asset, not a withdrawal of money.
                    var use = try Figures(try await compile("equity-reallocation", entries: withdrawal("owner.alfa", "BEivKapProPmv")), calendar: calendar)
                    try Expect.equal(try use.value(.privateWithdrawals, in: march), 40, "use.business")
                    let parts = try use.owners(in: march).map { try use.value(.privateWithdrawals, of: $0, in: march) }
                    try Expect.equal(parts, [40, 0], "use.owners")

                    var stray = try Figures(try await compile("equity-reallocation", entries: withdrawal("audit_bank", "BEivKapProPok")), calendar: calendar)
                    let alfa = stray.owners(in: march)[0]
                    do {
                        _ = try stray.value(.privateWithdrawals, of: alfa, in: march)
                        try Expect.true(false, "stray.must-throw")
                    } catch FigureError.unassigned(_, _, let amount) {
                        try Expect.equal(amount, 40, "stray.amount")
                    }
                },

                // 28% of 4,000 is 1,120, over the owners as they paid: 25% and 75%.
                Step("the KIA is divided by who invested") {
                    let camera = """
                    entity {
                        use alias kia_equipment
                        unit camera {
                            details { Synthetic camera; not a real asset. }
                            profile {
                                acquisition {
                                    date { year = 2025; month = 2; day = 1 }
                                    entry = 1
                                    account = BMvaBeiVvpIna
                                    valuation { acquisition_cost { direct = 4000.00; indirect = 0.00 } }
                                }
                                commission_date { year = 2025; month = 2; day = 1 }
                            }
                            kia { shares { percentage { owner.alfa = 25.00; owner.bravo = 75.00 } } }
                        }
                    }
                    """
                    var figures = try Figures(try await compile("equity-reallocation", assets: camera), calendar: calendar)
                    let year = FigurePeriod("2025")!
                    let owners = figures.owners(in: year)
                    try Expect.equal(try figures.value(.kiaDeduction, in: year), 1120, "kia.business")
                    try Expect.equal(try owners.map { try figures.value(.kiaInvestments, of: $0, in: year) }, [1000, 3000], "kia.investments")
                    try Expect.equal(try owners.map { try figures.value(.kiaDeduction, of: $0, in: year) }, [280, 840], "kia.deduction")
                },

                Step("a check can be about one owner") {
                    func check(_ owner: String, _ figure: String = "net_profit") -> String {
                        issue("figure = \(figure); owner = \(owner); period { year = 2025; quarter = 1 }; against { source = \"return\"; amount = 500 }; difference = 50")
                    }
                    let result = try await compile("equity-reallocation", issues: check("owner.alfa"))
                    let checked = try IssueChecker.run(result, calendar: calendar)
                    try Expect.equal(checked[0].results[0].figure, 550, "owner-check.figure")
                    try Expect.equal(checked[0].results[0].state, .unchanged, "owner-check.state")
                    try Expect.contains(IssueCheckPrinter.renderText(checked), "alfa 2025Q1: 550.00, return: 500.00", "owner-check.print")

                    let shared = try await compile("equity-reallocation", issues: check("owner.shared"))
                    do {
                        _ = try IssueChecker.run(shared, calendar: calendar)
                        try Expect.true(false, "owner-check.shared")
                    } catch {
                        try Expect.contains("\(error) \(error.localizedDescription)", "divided over other owners", "owner-check.shared")
                    }

                    for (source, message) in [
                        (check("owner.nobody"), "nobody"),
                        (check("audit_bank"), "has no share in the business"),
                        (check("owner.alfa", "net_turnover"), "isn't divided over the owners"),
                    ] {
                        do {
                            _ = try await compile("equity-reallocation", issues: source)
                        } catch {
                            try Expect.contains("\(error) \(error.localizedDescription)", message, "owner-check.\(message)")
                            continue
                        }
                        try Expect.true(false, "owner-check.\(message)")
                    }
                },

                Step("a check that can't be calculated is refused") {
                    let rest = "against { source = \"x\"; amount = 1 }; difference = 1"
                    try await refuses(issue("figure = profit; period { year = 2019 }; \(rest)"), message: "no figure 'profit'")
                    try await refuses(issue("figure = vat_due; period { year = 2019 }; \(rest)"), message: "vat_due exists per quarter")
                    try await refuses(issue("figure = net_profit; period { year = 2019; quarter = 5 }; \(rest)"), message: "from 1 to 4")
                    try await refuses(issue("figure = net_profit; period { month = 1 }; \(rest)"), message: "needs a year")
                    try await refuses(issue("figure = net_profit; period { year = 2019 }; against = calculation; difference = 1"), message: "no calculation of its own")
                    try await refuses(issue("figure = net_profit; period { year = 2019 }; against { amount = 1 }; difference = 1"), message: "one source and one amount")
                    try await refuses(issue("figure = net_profit; period { year = 2019 }; against { source = \"x\"; amount = 1 }"), message: "needs a difference")
                    try await refuses(issue("figure = net_profit; period { year = 2019 }; against { source = \"x\"; amount = 1 }; difference = 0"), message: "isn't a discrepancy")
                    try await refuses(issue("figure = net_profit; period { year = 2019 }; \(rest)", kind: "question"), message: "Only a discrepancy")
                },
            ]
        }
    }
}
