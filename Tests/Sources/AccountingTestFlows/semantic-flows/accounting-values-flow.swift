import Accounting
import AccountingParsers
import Foundation
import TestFlows

private enum Values {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }()

    static func day(
        _ year: Int,
        _ month: Int = 1
    ) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1))!
    }

    static func state(
        _ year: Int,
        _ percent: Decimal
    ) throws -> OwnershipState {
        OwnershipState(date: day(year), share: try Percentage(percent))
    }

    static func division(
        _ alias: String,
        _ percent: Decimal
    ) throws -> OwnershipDivision {
        OwnershipDivision(
            owner: EntityRef(class: nil, family: nil, alias: try EntityAlias.parse(alias)),
            share: try Percentage(percent)
        )
    }

    static func timelineError(
        _ make: () throws -> OwnershipTimeline
    ) -> OwnershipTimeline.Error? {
        do {
            _ = try make()
            return nil
        } catch {
            return error as? OwnershipTimeline.Error
        }
    }

    /// The message of the error that parsing `body` as an entity gives.
    static func refusal(
        _ body: String
    ) -> String? {
        do {
            _ = try ECModelFixtures.parseEntities(
                "entity {\n    use alias alfa\n\(body)\n}\n",
                fileURL: URL(fileURLWithPath: "/project/config/entities/people/owner.ec")
            )
            return nil
        } catch {
            return (error as? ParserError)?.errorPresentation.message
        }
    }
}

extension AccountingTestFlowsSuite {
    /// Values that can only exist when they are right.
    static var valuesFlow: TestFlow {
        TestFlow(
            "accounting-values",
            tags: ["accounting", "integrity"]
        ) {
            Step("money is whole cents") {
                try Expect.equal(try Money(Decimal(string: "12.34")!).value, Decimal(string: "12.34")!, "money.cents")
                try Expect.true(ECModelFixtures.didThrow { _ = try Money(Decimal(string: "0.005")!) }, "money.half-cent")
                try Expect.true(ECModelFixtures.didThrow { _ = try Money(.nan) }, "money.nan")
                try Expect.equal(Money.round(Decimal(string: "0.005")!), Decimal(string: "0.01")!, "money.round-up")
                try Expect.equal(Money.round(Decimal(string: "-0.005")!), Decimal(string: "-0.01")!, "money.round-negative")
            }

            Step("a percentage is never confused with a fraction") {
                try Expect.equal(try Percentage(1).fraction, Decimal(string: "0.01")!, "percentage.one")
                try Expect.equal(try Percentage(fraction: 1), .whole, "percentage.fraction-one")
                try Expect.true(ECModelFixtures.didThrow { _ = try Percentage(101) }, "percentage.over")
                try Expect.true(ECModelFixtures.didThrow { _ = try Percentage(-1) }, "percentage.negative")
                try Expect.true(ECModelFixtures.didThrow { _ = try Percentage(fraction: 2) }, "percentage.fraction-over")
            }

            Step("both are plain numbers in JSON, and are checked when read") {
                struct Record: Codable, Equatable {
                    let amount: Money
                    let share: Percentage
                }

                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                let json = #"{"amount":1200.5,"share":60}"#
                let record = Record(amount: try Money(Decimal(string: "1200.5")!), share: try Percentage(60))

                try Expect.equal(String(decoding: try encoder.encode(record), as: UTF8.self), json, "json.encoded")
                try Expect.equal(try JSONDecoder().decode(Record.self, from: Data(json.utf8)), record, "json.decoded")
                try Expect.true(
                    ECModelFixtures.didThrow {
                        _ = try JSONDecoder().decode(Record.self, from: Data(#"{"amount":1,"share":160}"#.utf8))
                    },
                    "json.refused"
                )
            }

            Step("an ownership timeline has nothing before its start") {
                let timeline = try OwnershipTimeline(
                    start: Values.state(2024, 60),
                    changes: [
                        OwnershipChange(state: Values.state(2026, 40)),
                        OwnershipChange(state: Values.state(2025, 50)),
                    ]
                )

                try Expect.equal(timeline.share(on: Values.day(2023)), .zero, "timeline.before")
                try Expect.true(timeline.state(on: Values.day(2023)) == nil, "timeline.no-state-before")
                try Expect.equal(timeline.share(on: Values.day(2024)).percent, 60, "timeline.first-day")
                try Expect.equal(timeline.share(on: Values.day(2025, 6)).percent, 50, "timeline.in-order")
                try Expect.equal(timeline.share(on: Values.day(2026)).percent, 40, "timeline.change-day")
            }

            Step("an ownership timeline that can't be right doesn't exist") {
                try Expect.equal(
                    Values.timelineError {
                        try .init(start: Values.state(2024, 50), changes: [.init(state: Values.state(2024, 60))])
                    },
                    .changeNotAfterStart(Values.day(2024), start: Values.day(2024)),
                    "timeline.change-on-start"
                )
                try Expect.equal(
                    Values.timelineError {
                        try .init(
                            start: Values.state(2024, 50),
                            changes: [.init(state: Values.state(2025, 60)), .init(state: Values.state(2025, 70))]
                        )
                    },
                    .twoChanges(on: Values.day(2025)),
                    "timeline.two-changes"
                )
                try Expect.equal(
                    Values.timelineError {
                        try .init(
                            start: Values.state(2024, 0),
                            changes: [.init(state: Values.state(2025, 6), divisions: [Values.division("one", 50)])],
                            collapses: true
                        )
                    },
                    .collapsingButUndivided(on: Values.day(2025), total: 50),
                    "timeline.half-divided"
                )
                try Expect.equal(
                    Values.timelineError { try .init(start: Values.state(2024, 6), collapses: true) },
                    .collapsingButUndivided(on: Values.day(2024), total: 0),
                    "timeline.collapsing-from-the-start"
                )
                try Expect.equal(
                    Values.timelineError {
                        try .init(
                            start: Values.state(2024, 50),
                            changes: [
                                .init(
                                    state: Values.state(2025, 6),
                                    divisions: [Values.division("one", 60), Values.division("two", 60)]
                                )
                            ]
                        )
                    },
                    .dividedMoreThanWhole(on: Values.day(2025), total: 120),
                    "timeline.over-divided"
                )
            }

            Step("a declaration that can't be right is refused with the reason") {
                let ownership = "ownership { effective_date = 2025-01-01; percentage = 50 }\n"

                try Expect.equal(Values.refusal(ownership), nil, "refusal.valid")
                try Expect.equal(
                    Values.refusal("ownership { effective_date = 2025-01-01; percentage = 101 }"),
                    "101 isn't a percentage from 0 to 100.",
                    "refusal.percentage"
                )
                try Expect.equal(
                    Values.refusal(ownership + "rollforward { change { effective_date = 2024-01-01; percentage = 60 } }"),
                    "The ownership change on 2024-01-01 isn't after the start on 2025-01-01.",
                    "refusal.change-before-start"
                )
                try Expect.equal(
                    Values.refusal("rollforward { change { effective_date = 2024-01-01; percentage = 60 } }"),
                    "There is no ownership block to start from.",
                    "refusal.no-start"
                )
                try Expect.true(Values.refusal(ownership + ownership) != nil, "refusal.two-blocks")
                try Expect.equal(
                    Values.refusal("unit { use alias one; display { One }; kia { shares { percentage { alfa = 60; beta = 30 } } } }"),
                    "The KIA shares add up to 90%, not 100%.",
                    "refusal.kia"
                )
            }

            Step("KIA shares divide the whole cost") {
                func owner(_ alias: String) throws -> EntityRef {
                    EntityRef(class: nil, family: nil, alias: try EntityAlias.parse(alias))
                }

                let percentages = try KIAShares(.percentages([
                    .init(owner: owner("one"), value: Percentage(60)),
                    .init(owner: owner("two"), value: Percentage(40)),
                ]))
                try Expect.equal(try percentages.divide(2000).map(\.amount), [1200, 800], "kia.percentages")

                let amounts = try KIAShares(.amounts([
                    .init(owner: owner("one"), value: 1500),
                    .init(owner: owner("two"), value: 500),
                ]))
                try Expect.equal(try amounts.divide(2000).map(\.percentage), [75, 25], "kia.amounts")
                try Expect.true(ECModelFixtures.didThrow { _ = try amounts.divide(2100) }, "kia.amounts-differ")
                try Expect.true(ECModelFixtures.didThrow { _ = try percentages.divide(0) }, "kia.no-cost")
            }

            Step("accounts declared by hand are read, for a chart other than RGS") {
                let accounts = try ECAccountsReader().read("""
                    account {
                        use code 10201
                        label { Bank, main account }
                        direction = debit
                        level = 4
                        identifiers { rgs = BLimBanRba }
                        applicability { zzp = yes; ez = 1 }
                    }
                    account { use code 80; label = "Turnover"; direction = cr }
                    """)
                try Expect.equal(accounts.map(\.code), ["10201", "80"], "accounts.codes")
                try Expect.equal(accounts.map(\.label), [" Bank, main account ", "Turnover"], "accounts.labels")
                try Expect.equal(accounts.map(\.direction), [.debit, .credit], "accounts.directions")
                try Expect.equal(accounts.first?.identifiers?.rgs, "BLimBanRba", "accounts.rgs")
                try Expect.equal(accounts.first?.applicability?.ez, "1", "accounts.applicability")
                try Expect.true(ECModelFixtures.didThrow { _ = try ECAccountsReader().read("account { label = \"x\" }") }, "accounts.code-required")
            }

            Step("a transaction's net is gross minus fee") {
                try Expect.equal(
                    try TransactionAmount(.init(currency: "EUR", gross: 100, fee: 2, net: 98)).net,
                    98,
                    "transaction.valid"
                )
                try Expect.true(
                    ECModelFixtures.didThrow { _ = try TransactionAmount(.init(currency: "EUR", gross: 100, fee: 2, net: 99)) },
                    "transaction.net-differs"
                )
                try Expect.true(
                    ECModelFixtures.didThrow { _ = try TransactionAmount(.init(currency: "euro", gross: 100)) },
                    "transaction.currency"
                )
            }
        }
    }
}
