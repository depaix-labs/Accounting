import Accounting
import AccountingCompiler
import Foundation
import plate
import Primitives
import TestFlows

extension AccountingTestFlowsSuite {
    static var accountingInvarianceFlow: TestFlow {
        TestFlow(
            "accounting-invariance",
            tags: ["accounting", "invariance"]
        ) {
            Step("an entry that isn't balanced can't be linked") {
                let entries = try ECModelFixtures.linkEntries(
                    ECModelFixtures.validResolutionEntrySource
                )
                try Expect.equal(entries.count, 2, "linked fixture count")

                let entry = entries[0]
                let half = Array(entry.lines.prefix(1))
                let amount = half[0].amount.value

                do {
                    _ = try LinkedEntry(.init(id: entry.id, date: entry.date, lines: half))
                    try Expect.true(false, "unbalanced entry fails")
                } catch let error as LinkedEntry.Error {
                    let isDebit = half[0].direction == .debit
                    try Expect.equal(
                        error,
                        .unbalanced(debit: isDebit ? amount : 0, credit: isDebit ? 0 : amount),
                        "both sides of the imbalance"
                    )
                }
            }

            Step("depreciation audit horizons never depend on the current date") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                do {
                    _ = try DepreciationAuditHorizon.endOfMonth(using: [], calendar: calendar)
                    try Expect.true(false, "empty resolved ledger cannot infer an audit month")
                } catch let error as DepreciationAuditHorizonError {
                    try Expect.equal(error, .noEntries, "typed missing-horizon error")
                }

                let resolved = try ECModelFixtures.linkEntries(
                    ECModelFixtures.validResolutionEntrySource
                )
                let horizon = try DepreciationAuditHorizon.endOfMonth(
                    using: resolved, calendar: calendar
                )
                let components = calendar.dateComponents([.year, .month, .day], from: horizon)
                try Expect.equal(components.year, 2026, "historical horizon year")
                try Expect.equal(components.month, 8, "historical horizon month")
                try Expect.equal(components.day, 31, "historical horizon final day")

                let fixedEnd = Date(timeIntervalSince1970: 0)
                let emptyReport = try DepreciationAuditRunner.run(
                    entities: EntityStore([:]),
                    accounts: AccountStore(nodes: []),
                    linkedEntries: [],
                    through: fixedEnd,
                    options: .init(calendar: periodCalendar(timeZone: .gmt))
                )
                try Expect.equal(emptyReport.horizonEnd, fixedEnd, "explicit horizon permits empty ledger")
            }

            Step("ownership reporting dates remain explicit for unbounded windows") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(secondsFromGMT: 0)!

                let historical = calendar.date(from: DateComponents(
                    year: 2022, month: 6, day: 15
                ))!
                let changeDate = calendar.date(from: DateComponents(
                    year: 2025, month: 1, day: 1
                ))!
                let later = calendar.date(from: DateComponents(
                    year: 2026, month: 6, day: 15
                ))!

                let ownership = try OwnershipTimeline(
                    start: OwnershipState(date: historical, share: Percentage(25)),
                    changes: [
                        OwnershipChange(state: OwnershipState(date: changeDate, share: Percentage(75)))
                    ]
                )

                let lifetime = PeriodSlicer.resolve(
                    shape: .init(kind: .lifetime),
                    anchor: historical,
                    calendar: calendar
                )
                try Expect.equal(lifetime.window.to, nil, "lifetime window is open-ended")
                try Expect.equal(
                    ownership.share(on: lifetime.window.to ?? historical).percent,
                    Decimal(25),
                    "unbounded historical reporting retains historical ownership"
                )
                try Expect.equal(
                    ownership.share(on: lifetime.window.to ?? later).percent,
                    Decimal(75),
                    "changing the explicit anchor changes the ownership snapshot"
                )

                let bounded = PeriodSlicer.resolve(
                    shape: .init(kind: .year),
                    anchor: historical,
                    calendar: calendar
                )
                try Expect.true(bounded.window.to != nil, "year window has an end date")
                try Expect.equal(
                    ownership.share(on: bounded.window.to ?? later).percent,
                    Decimal(25),
                    "bounded window end takes precedence over a later anchor"
                )
                try Expect.true(
                    bounded.previous?.to != nil,
                    "previous calendar-year comparison has a fixed end date"
                )
            }

            Step("transaction identity and reference rules") {
                let amount = try TransactionAmount(.init(currency: "EUR", gross: 10))
                let first = Transaction(
                    id: 10,
                    date: .absolute(Date(timeIntervalSince1970: 0)),
                    source: .manual,
                    amount: amount,
                    status: .cleared
                )

                try Expect.true(
                    ECModelFixtures.didThrow { _ = try TransactionStore([first, first]) },
                    "duplicate transaction IDs rejected"
                )

                let store = try TransactionStore([first])
                try Expect.equal(try store.resolveAll(ids: [10], at: nil), [TransactionKey(10)], "known reference")
                try Expect.true(
                    ECModelFixtures.didThrow { _ = try store.resolveAll(ids: [11], at: nil) },
                    "unknown reference rejected"
                )
            }

            Step("ownership timeline validates every effective-date boundary") {
                let initial = Date(timeIntervalSince1970: 100)
                let revised = Date(timeIntervalSince1970: 200)
                let abolished = Date(timeIntervalSince1970: 300)

                func owner(
                    _ alias: String,
                    initialPercent: Decimal,
                    revisedPercent: Decimal,
                    finalPercent: Decimal
                ) throws -> (EntityKey, EntityDef) {
                    let key = try EntityKey(
                        class: "owner",
                        family: "partner",
                        alias: EntityAlias.parse(alias)
                    )
                    let ownership = try OwnershipTimeline(
                        start: OwnershipState(date: initial, share: Percentage(initialPercent)),
                        changes: [
                            OwnershipChange(state: OwnershipState(date: revised, share: Percentage(revisedPercent))),
                            OwnershipChange(state: OwnershipState(date: abolished, share: Percentage(finalPercent)))
                        ]
                    )
                    return (key, EntityDef(key: key, ownership: ownership))
                }

                let levi = try owner("levi", initialPercent: 50, revisedPercent: 47, finalPercent: 50)
                let casper = try owner("casper", initialPercent: 50, revisedPercent: 47, finalPercent: 50)
                let reallocation = try owner("reallocation", initialPercent: 0, revisedPercent: 6, finalPercent: 0)
                let valid = EntityStore(Dictionary(uniqueKeysWithValues: [levi, casper, reallocation]))
                try valid.validateOwnership(timeZone: .current)
                try Expect.equal(
                    valid.ownershipSlices(asOf: abolished).reduce(Decimal.zero) { $0 + $1.share.fraction },
                    Decimal(1),
                    "zero reallocation restores full direct ownership"
                )

                let excess = try owner("levi", initialPercent: 50, revisedPercent: 48, finalPercent: 50)
                let invalid = EntityStore(Dictionary(uniqueKeysWithValues: [excess, casper, reallocation]))
                try Expect.true(
                    ECModelFixtures.didThrow { try invalid.validateOwnership(timeZone: .current) },
                    "101% at an intermediate effective date must fail"
                )

                let zero = try owner("zero", initialPercent: 0, revisedPercent: 0, finalPercent: 0)
                try Expect.true(
                    ECModelFixtures.didThrow {
                        try EntityStore(Dictionary(uniqueKeysWithValues: [zero])).validateOwnership(timeZone: .current)
                    },
                    "an ownership history totaling zero must fail"
                )

                let ninetyNine = try owner("ninety_nine", initialPercent: 99, revisedPercent: 99, finalPercent: 99)
                let one = try owner("one", initialPercent: 1, revisedPercent: 1, finalPercent: 1)
                let tinyShare = EntityStore(Dictionary(uniqueKeysWithValues: [ninetyNine, one]))
                try tinyShare.validateOwnership(timeZone: .current)
                let oneID = tinyShare.idIndex[one.0]
                let oneSlice = tinyShare.ownershipSlices(asOf: revised).first { $0.entityId == oneID }
                try Expect.equal(oneSlice?.share.fraction, Decimal(1) / 100, "1.00 means 1%, not 100%")

                try EntityStore([:]).validateOwnership(timeZone: .current)
            }

            Step("ownership diagnostics respect configured timezone and DST") {
                guard let timeZone = TimeZone(identifier: "Europe/Amsterdam"),
                      let spring = parseLocalDateString("2026-03-29", timeZone: timeZone),
                      let summer = parseLocalDateString("2026-07-01", timeZone: timeZone),
                      let autumn = parseLocalDateString("2026-10-27", timeZone: timeZone)
                else {
                    try Expect.true(false, "Amsterdam timezone and local dates must resolve")
                    return
                }

                func expectInvalidTotal(on date: Date, displayedAs expectedDate: String) throws {
                    let key = try EntityKey(
                        class: "owner",
                        family: "partner",
                        alias: EntityAlias.parse("timezone_test")
                    )
                    let ownership = try OwnershipTimeline(
                        start: OwnershipState(date: date, share: Percentage(95))
                    )
                    let store = EntityStore([
                        key: EntityDef(key: key, ownership: ownership)
                    ])

                    do {
                        try store.validateOwnership(timeZone: timeZone)
                        try Expect.true(false, "95% ownership must be rejected")
                    } catch let error as OwnershipTotalError {
                        try Expect.equal(
                            error.errorPresentation.message,
                            "The owners together have 95% on \(expectedDate), not 100%.",
                            "ownership error uses project-local calendar date"
                        )
                    }
                }

                try expectInvalidTotal(on: spring, displayedAs: "2026-03-29")
                try expectInvalidTotal(on: summer, displayedAs: "2026-07-01")
                try expectInvalidTotal(on: autumn, displayedAs: "2026-10-27")

                try Expect.equal(
                    OwnershipTimeline.Error.twoChanges(on: autumn).message(timeZone: timeZone),
                    "The ownership changes twice on 2026-10-27."
                )
                try Expect.equal(
                    OwnershipTimeline.Error.changeNotAfterStart(autumn, start: spring).message(timeZone: timeZone),
                    "The ownership change on 2026-10-27 isn't after the start on 2026-03-29."
                )
            }
        }
    }
}
