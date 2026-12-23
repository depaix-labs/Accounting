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
                    ("impossible-date", StrictInput.owner(date: "{ year = 2025 month = 2 day = 30 }")),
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
                        StrictInput.asset("method = straight_line \(text)")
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
                            StrictInput.asset("method = straight_line rollforward { capex { amount = 100 } }")
                        )
                    },
                    "rollforward.not-calculated"
                )
                try Expect.true(
                    ECModelFixtures.didThrow {
                        _ = try StrictInput.entities(StrictInput.asset("method = straight_line useful_life = 0"))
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
