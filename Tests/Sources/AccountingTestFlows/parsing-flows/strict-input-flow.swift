import Accounting
import AccountingParsers
import Foundation
import TestFlows

private enum StrictInput {
    static func entry(
        date: String = "2025-02-01",
        bank: String = "debit = 100.00",
        entity: String = "audit_bank"
    ) -> String {
        """
        entry {
            id = 1
            date = \(date)
            sort regular

            for (\(entity)) in (BLimBanRba) { \(bank) }
            for (audit_revenue) in (WOmzNodOdh) { credit = 100.00 }
        }
        """
    }

    static func owner(
        _ block: String = "entity",
        date: String = "= 2025-01-01",
        rest: String = ""
    ) -> String {
        """
        \(block) {
            use alias alfa
            display { Alfa }

            ownership {
                effective_date \(date)
                percentage = 100.00
            }
            \(rest)
        }
        """
    }

    static func entities(
        _ source: String
    ) throws -> [EntityDef] {
        try ECModelFixtures.parseEntities(
            source,
            fileURL: URL(fileURLWithPath: "/project/config/entities/people/owner.ec")
        )
    }

    static func asset(
        _ depreciation: String
    ) -> String {
        """
        entity {
            use alias tool
            display { Tool }

            unit {
                use alias one
                display { One }

                depreciation {
                    account = WAfsAmvBei
                    contra = BMvaBeiCaeAfs
                    useful_life = 1
                    \(depreciation)
                }
            }
        }
        """
    }
}

extension AccountingTestFlowsSuite {
    /// Input that used to be misread or skipped without a word.
    static var strictInputFlow: TestFlow {
        TestFlow(
            "accounting-strict-input",
            tags: ["accounting", "parser", "integrity"]
        ) {
            Step("entries that can't be read exactly are refused") {
                try Expect.equal(try ECModelFixtures.parseEntries(StrictInput.entry()).count, 1, "entry.valid")

                for (text, amount) in [
                    ("1200", 1200), ("1200.5", Decimal(string: "1200.5")!), ("1,200", 1200),
                    ("1,200.50", Decimal(string: "1200.5")!), ("12,345,678.90", Decimal(string: "12345678.9")!),
                ] as [(String, Decimal)] {
                    try Expect.equal(
                        try ECModelFixtures.parseEntries(StrictInput.entry(bank: "debit = \(text)")).first?.lines.first?.amount.value,
                        amount,
                        "amount.\(text)"
                    )
                }

                for text in ["1.200", "1,20", "1.200,50", "12,34", "1234,567", "1,2345", "1,200.505", "1,200,50", "1."] {
                    try Expect.true(
                        ECModelFixtures.didThrow {
                            _ = try ECModelFixtures.parseEntries(StrictInput.entry(bank: "debit = \(text)"))
                        },
                        "amount.refused-\(text)"
                    )
                }

                for (name, source) in [
                    ("compact-date", StrictInput.entry(date: "20250201")),
                    ("no-entity", StrictInput.entry(entity: "")),
                    ("no-lines-no-reason", "entry {\n id = 1\n date = 2025-02-01\n sort regular\n}\n"),
                ] {
                    try Expect.true(
                        ECModelFixtures.didThrow { _ = try ECModelFixtures.parseEntries(source) },
                        "entry.\(name)"
                    )
                }

                try Expect.equal(
                    try ECModelFixtures.parseEntries(
                        "entry {\n id = 1\n date = 2025-02-01\n sort regular\n details { Refunded the same day }\n}\n"
                    ).first?.lines.count,
                    0,
                    "entry.no-lines-with-a-reason"
                )
            }

            Step("entities that can't be read exactly are refused") {
                try Expect.equal(
                    try StrictInput.entities(StrictInput.owner()).first?.ownership?.start.share.percent,
                    100,
                    "entity.valid"
                )

                for (name, source) in [
                    ("misspelled-block", StrictInput.owner("entty")),
                    ("impossible-date", StrictInput.owner(date: "{ year = 2025; month = 2; day = 30 }")),
                    ("change-without-percentage", StrictInput.owner(rest: "rollforward { change { effective_date = 2025-03-01 } }")),
                ] {
                    try Expect.true(
                        ECModelFixtures.didThrow { _ = try StrictInput.entities(source) },
                        "entity.\(name)"
                    )
                }

                let annotated = try StrictInput.entities(StrictInput.owner(rest: "metadata { note = kept }")).first
                try Expect.equal(annotated?.ownership?.start.share.percent, 100, "entity.metadata-keeps-ownership")
                try Expect.equal(annotated?.metadata["note"], "kept", "entity.metadata")
            }

            Step("a reference never lands on a lookalike") {
                let laptop = try EntityKey(class: "objects", family: "usable", alias: EntityAlias.parse("laptop"))
                let store = EntityStore([laptop: EntityDef(key: laptop)])

                func resolve(
                    class: String? = nil,
                    _ alias: String
                ) throws -> EntityKey {
                    try store.resolve(
                        EntityRef(class: `class`, family: nil, alias: EntityAlias.parse(alias)),
                        at: nil
                    ).key
                }

                try Expect.equal(try resolve("laptop"), laptop, "reference.alias")
                try Expect.equal(try resolve(class: "objects", "laptop"), laptop, "reference.class")
                try Expect.true(ECModelFixtures.didThrow { _ = try resolve(class: "people", "laptop") }, "reference.wrong-class")
                try Expect.true(ECModelFixtures.didThrow { _ = try resolve("laptop#typo") }, "reference.wrong-variant")
            }

            Step("a residual value is what it says") {
                func residual(
                    _ text: String
                ) throws -> Decimal? {
                    let entities = try StrictInput.entities(
                        StrictInput.asset("method = straight_line; \(text)")
                    )
                    let declared = entities.lazy.compactMap { $0.depreciation?.residual }.first

                    return declared?.amount(of: 1200)
                }

                try Expect.equal(try residual("residual_value { percentage = 20 }"), 240, "residual.percentage")
                try Expect.equal(try residual("residual_value { percentage = 1 }"), 12, "residual.one-percent")
                try Expect.equal(try residual("residual_percent = 1"), 12, "residual.percent-field")
                try Expect.equal(try residual("residual_value = 50"), 50, "residual.amount")
                try Expect.equal(try residual("residual_value { amount = 300 }"), 300, "residual.amount-block")
                try Expect.true(
                    ECModelFixtures.didThrow { _ = try StrictInput.entities(StrictInput.asset("method = ddb")) },
                    "method.not-calculated"
                )
                try Expect.true(
                    ECModelFixtures.didThrow {
                        _ = try StrictInput.entities(
                            StrictInput.asset("method = straight_line; rollforward { capex { amount = 100 } }")
                        )
                    },
                    "rollforward.not-calculated"
                )
                try Expect.true(
                    ECModelFixtures.didThrow {
                        _ = try StrictInput.entities(StrictInput.asset("method = straight_line; useful_life = 0"))
                    },
                    "life.zero"
                )
            }

            Step("an error says what is wrong and exactly where") {
                do {
                    _ = try StrictInput.entities("entity {\n    use alias alfa\n    ownership {\n        effective_date = 2025-01-01\n        share = 100.00\n    }\n}\n")
                    try Expect.true(false, "error.must-throw")
                } catch let error as ParserError {
                    try Expect.equal(
                        error.errorPresentation.message,
                        "Expected 'effective_date', 'date', 'percentage' or '}', but found 'share'.",
                        "error.message"
                    )
                    try Expect.equal(
                        error.errorPresentation.reason,
                        "In /project/config/entities/people/owner.ec:5:9.",
                        "error.place"
                    )
                }
            }

            Step("every amount in a block is a line of its own") {
                func lines(_ body: String) throws -> [Line] {
                    try ECModelFixtures.parseEntries("entry {\n id = 1\n date = 2025-02-01\n \(body)\n}\n").first?.lines ?? []
                }
                func written(_ lines: [Line]) -> [String] {
                    lines.map { "\($0.direction == .debit ? "debit" : "credit") \($0.amount.value)" }
                }

                let several = try lines("for (audit_bank) in (BLimBanRba) { debit = 10.00; credit = 1.00; debit = 2.50; add = 3 }")
                try Expect.equal(written(several), ["debit 10", "credit 1", "debit 2.5"], "amounts.order")
                try Expect.equal(Set(several).count, 3, "amounts.own-place")
                try Expect.equal(several.map { $0.adjustment?.count ?? 0 }, [3, 0, 0], "amounts.stock-once")

                let same = try lines("for (audit_bank) in (BLimBanRba) { debit = 5.00; debit = 5.00 }")
                try Expect.equal(Set(same).count, 2, "amounts.equal-ones-stay-apart")

                let every = try lines("for (alfa, beta) in (BLimBanRba) { debit = 1.00; debit = 2.00 }")
                try Expect.equal(
                    every.map { "\($0.entity.alias.string) \($0.amount.value)" },
                    ["alfa 1", "alfa 2", "beta 1", "beta 2"],
                    "amounts.per-entity"
                )
                try Expect.equal(
                    written(try lines("in (BLimBanRba) for (alfa) { credit = 1.00; credit = 2.00 }")),
                    ["credit 1", "credit 2"],
                    "amounts.in-line"
                )
                try Expect.equal(
                    written(try lines("posting { entity = alfa; account = BLimBanRba; debit = 10.00; credit = 99.00 }")),
                    ["debit 10", "credit 99"],
                    "amounts.posting"
                )
            }

            Step("a field that is there twice, or not at all, is refused by name") {
                let zone = TimeZone(identifier: "Europe/Amsterdam")!
                let line = "for (alfa) in (BLimBanRba) { debit = 1.00 }"
                func entry(_ body: String) -> () throws -> Void {
                    { _ = try ECModelFixtures.parseEntries("entry { \(body) }") }
                }
                func transaction(_ body: String) -> () throws -> Void {
                    { _ = try ECTransactionsReader(timeZone: zone).read("transaction { date = 2025-02-01; source = bank; \(body) }") }
                }
                func entity(_ rest: String) -> () throws -> Void {
                    { _ = try StrictInput.entities(StrictInput.owner(rest: rest)) }
                }
                let amount = "amount { currency = EUR; gross = 1.00 }"

                for (message, read) in [
                    ("An entry needs an id.", entry("date = 2025-02-01; \(line)")),
                    ("An entry needs a date.", entry("id = 1; \(line)")),
                    ("An entry has one id.", entry("id = 1; id = 2; date = 2025-02-01; \(line)")),
                    ("An entry has one details block.", entry("id = 1; date = 2025-02-01; \(line); details { a }; details { b }")),
                    ("An entry has one mistake.", entry("id = 1; date = 2025-02-01; \(line); mistake { details { a } }; mistake { details { b } }")),
                    ("A line needs an amount: debit = … or credit = ….", entry("id = 1; date = 2025-02-01; for (alfa) in (BLimBanRba) { }")),
                    ("A posting has one account.", entry("id = 1; date = 2025-02-01; posting { entity = alfa; account = BLimBanRba; account = WOmzNodOdh; debit = 1.00 }")),
                    ("A vat block needs a period.", entry("id = 1; date = 2025-02-01; \(line); vat { kind = filing }")),
                    ("A period has one year.", entry("id = 1; date = 2025-02-01; \(line); vat { period { year = 2025; year = 2026; quarter = 1 } }")),
                    ("A transaction has one id.", transaction("id = 1; id = 2; \(amount)")),
                    ("A transaction has one amount block.", transaction("id = 1; \(amount); \(amount)")),
                    ("An amount has one gross.", transaction("id = 1; amount { currency = EUR; gross = 1.00; gross = 2.00 }")),
                    ("An entity has one ownership block.", entity("ownership { date = 2025-01-01; percentage = 1 }")),
                    ("An entity has one display block.", entity("display { Again }")),
                    ("A change needs a percentage.", entity("rollforward { change { date = 2025-03-01 } }")),
                ] as [(String, () throws -> Void)] {
                    do {
                        try read()
                        try Expect.true(false, "accepted: \(message)")
                    } catch let error as ParserError {
                        try Expect.equal(error.errorPresentation.message, message, message)
                    }
                }
            }

            Step("statements in a block stand on their own line or after a semicolon") {
                func entry(_ body: String) throws -> Entry? {
                    let entries = try ECModelFixtures.parseEntries("entry {\n id = 1\n date = 2025-02-01\n \(body)\n}\n")
                    return entries.first
                }
                let line = "for (alfa) in (BLimBanRba) { debit = 1.00 }"

                for body in [
                    "for (alfa) in (BLimBanRba) { debit = 1.00; credit = 2.00; }",
                    "for (alfa) in (BLimBanRba) {\n debit = 1.00 // first\n credit = 2.00\n}",
                    "for (alfa)\n in (BLimBanRba)\n { debit =\n 1.00;\n credit = 2.00 }",
                ] {
                    let lines = try entry(body)?.lines ?? []
                    try Expect.equal(lines.count, 2, body)
                }
                for body in [
                    "metadata { a = one two; b = 3 }", "metadata { a = one two, b = 3 }", "metadata { a = one two\n b = 3; }",
                ] {
                    let metadata = try entry("\(line)\n \(body)")?.metadata ?? [:]
                    try Expect.equal(metadata, ["a": "one two", "b": "3"], body)
                }

                for (message, body) in [
                    ("Put a newline or ';' before 'credit'.", "for (alfa) in (BLimBanRba) { debit = 1.00 credit = 2.00 }"),
                    ("Put a newline or ';' before 'details'.", "\(line) details { a }"),
                    ("Put a newline or ';' before 'quarter'.", "\(line)\n vat { period { year = 2025 quarter = 1 } }"),
                    ("Put a newline, ';' or ',' before 'b'.", "\(line)\n metadata { a = one b = 3 }"),
                ] {
                    do {
                        _ = try entry(body)
                        try Expect.true(false, "accepted: \(body)")
                    } catch let error as ParserError {
                        try Expect.equal(error.errorPresentation.message, message, body)
                    }
                }

                let onOneLine = try StrictInput.entities("entity { use alias people.owners.alfa; display { Alfa }; type person; }")
                let onLines = try StrictInput.entities("entity {\nuse alias people.owners.alfa\ndisplay { Alfa }\ntype person\n}")
                try Expect.equal(String(describing: onOneLine), String(describing: onLines), "entity.same-either-way")

                let tokens = ECTokenizer.tokenize("entry { id = 1; sort regular }", flavor: .entries)
                try Expect.equal(tokens.diagnostics.count, 0, "editor.no-diagnostic")
                try Expect.true(tokens.tokens.contains(.semicolon), "editor.token")
            }

            Step("punctuation a file kind doesn't use is still named in the error") {
                let zone = TimeZone(identifier: "Europe/Amsterdam")!
                let reads: [(name: String, found: String, read: () throws -> Void)] = [
                    ("transactions", "(", {
                        _ = try ECTransactionsReader(timeZone: zone).read("transaction { counterparty { name = (alfa) } }")
                    }),
                    ("settings", ",", {
                        _ = try ECSettingsReader().read("settings { checks { warnings_as_errors = true, } }")
                    }),
                ]
                for (name, found, read) in reads {
                    do {
                        try read()
                        try Expect.true(false, "\(name).must-throw")
                    } catch let error as ParserError {
                        let message = error.errorPresentation.message
                        try Expect.true(
                            message.hasPrefix("Expected ") && message.hasSuffix(", but found '\(found)'."),
                            "\(name).message: \(message)"
                        )
                    }
                }
            }
        }
    }
}
