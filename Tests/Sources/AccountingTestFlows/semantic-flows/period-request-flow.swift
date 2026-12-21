import Accounting
import Foundation
import TestFlows

private enum PeriodRequestFixture {
    static let timeZone = TimeZone(identifier: "Europe/Amsterdam")!
    static let calendar = periodCalendar(timeZone: timeZone)

    static func day(
        _ year: Int,
        _ month: Int,
        _ day: Int
    ) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    static func endOf(
        _ date: Date
    ) -> Date {
        calendar.date(byAdding: .day, value: 1, to: date)!.addingTimeInterval(-1)
    }

    static func window(
        _ kind: PeriodKind,
        toDate: Bool = true,
        anchor: String? = nil,
        from: String? = nil,
        to: String? = nil
    ) throws -> PeriodWindow {
        try PeriodSlicer.resolve(
            shape: .init(kind: kind, rangeToDate: toDate),
            anchor: anchor,
            customFrom: from,
            customTo: to,
            defaultAnchor: day(2026, 8, 15),
            now: day(2026, 8, 15),
            timeZone: timeZone
        ).windows.window
    }
}

extension AccountingTestFlowsSuite {
    static var periodRequestFlow: TestFlow {
        TestFlow(
            "accounting-period-request",
            tags: ["accounting", "period", "arguments"]
        ) {
            Step("to-date with a whole period runs through today or its end") {
                try Expect.equal(try PeriodRequestFixture.window(.year, anchor: "2026"), .init(from: PeriodRequestFixture.day(2026, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 8, 15)), timeZone: PeriodRequestFixture.timeZone), "year.running")
                try Expect.equal(try PeriodRequestFixture.window(.year, anchor: "2025"), .init(from: PeriodRequestFixture.day(2025, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2025, 12, 31)), timeZone: PeriodRequestFixture.timeZone), "year.past")
                try Expect.equal(try PeriodRequestFixture.window(.quarter, anchor: "2026Q3"), .init(from: PeriodRequestFixture.day(2026, 7, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 8, 15)), timeZone: PeriodRequestFixture.timeZone), "quarter.running")
                try Expect.equal(try PeriodRequestFixture.window(.quarter, anchor: "2026Q2"), .init(from: PeriodRequestFixture.day(2026, 4, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 6, 30)), timeZone: PeriodRequestFixture.timeZone), "quarter.past")
            }

            Step("to-date with a day stops at that day") {
                try Expect.equal(try PeriodRequestFixture.window(.year, anchor: "2026-03-10"), .init(from: PeriodRequestFixture.day(2026, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 3, 10)), timeZone: PeriodRequestFixture.timeZone), "year.day")
                try Expect.equal(try PeriodRequestFixture.window(.month), .init(from: PeriodRequestFixture.day(2026, 8, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 8, 15)), timeZone: PeriodRequestFixture.timeZone), "month.default")
            }

            Step("a custom range includes both days and needs at least one") {
                try Expect.equal(
                    try PeriodRequestFixture.window(.custom, toDate: false, from: "2025-01-01", to: "2025-12-31"),
                    .init(from: PeriodRequestFixture.day(2025, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2025, 12, 31)), timeZone: PeriodRequestFixture.timeZone),
                    "custom.both-days"
                )

                do {
                    _ = try PeriodRequestFixture.window(.custom, toDate: false)
                    try Expect.true(false, "custom.must-throw")
                } catch PeriodAnchorParseError.missingCustomRange {}
            }

            Step("days are shown in the zone of the books, not of the machine") {
                // Midnight in Kiritimati (+14) is the previous day almost everywhere else.
                let timeZone = TimeZone(identifier: "Pacific/Kiritimati")!
                let period = try PeriodSlicer.resolve(
                    shape: .init(kind: .quarter),
                    anchor: "2026Q2",
                    customFrom: nil,
                    customTo: nil,
                    timeZone: timeZone
                ).windows.window

                try Expect.equal(period.filenameSlug(), "2026-04-01_to_2026-06-30", "zone.slug")
                try Expect.contains(period.string(), "Apr", "zone.first-month")
                try Expect.equal(
                    period.from.map { localDateString($0, timeZone: timeZone) },
                    "2026-04-01",
                    "zone.first-day"
                )
            }
        }
    }
}
