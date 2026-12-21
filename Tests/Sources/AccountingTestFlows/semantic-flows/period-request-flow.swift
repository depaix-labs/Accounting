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
                try Expect.equal(try PeriodRequestFixture.window(.year, anchor: "2026"), .init(from: PeriodRequestFixture.day(2026, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 8, 15))), "year.running")
                try Expect.equal(try PeriodRequestFixture.window(.year, anchor: "2025"), .init(from: PeriodRequestFixture.day(2025, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2025, 12, 31))), "year.past")
                try Expect.equal(try PeriodRequestFixture.window(.quarter, anchor: "2026Q3"), .init(from: PeriodRequestFixture.day(2026, 7, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 8, 15))), "quarter.running")
                try Expect.equal(try PeriodRequestFixture.window(.quarter, anchor: "2026Q2"), .init(from: PeriodRequestFixture.day(2026, 4, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 6, 30))), "quarter.past")
            }

            Step("to-date with a day stops at that day") {
                try Expect.equal(try PeriodRequestFixture.window(.year, anchor: "2026-03-10"), .init(from: PeriodRequestFixture.day(2026, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 3, 10))), "year.day")
                try Expect.equal(try PeriodRequestFixture.window(.month), .init(from: PeriodRequestFixture.day(2026, 8, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2026, 8, 15))), "month.default")
            }

            Step("a custom range includes both days and needs at least one") {
                try Expect.equal(
                    try PeriodRequestFixture.window(.custom, toDate: false, from: "2025-01-01", to: "2025-12-31"),
                    .init(from: PeriodRequestFixture.day(2025, 1, 1), to: PeriodRequestFixture.endOf(PeriodRequestFixture.day(2025, 12, 31))),
                    "custom.both-days"
                )

                do {
                    _ = try PeriodRequestFixture.window(.custom, toDate: false)
                    try Expect.true(false, "custom.must-throw")
                } catch PeriodAnchorParseError.missingCustomRange {}
            }
        }
    }
}
