import Accounting
import Foundation
import TestFlows

private enum DepreciationProjectionFixture {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }()

    static func day(
        _ year: Int,
        _ month: Int,
        _ day: Int
    ) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    static func slices(
        cost: Money,
        years: Decimal,
        residual: Percentage = .zero,
        start: Date,
        through: Date,
        granularity: DepreciationGranularity = .monthly
    ) throws -> [DepreciationSlice] {
        DepreciationConfig(
            method: .straight_line,
            acquisitionCost: AssetAcquisitionCost(direct: cost),
            usefulLifeYears: years,
            residual: .percentage(residual),
            effectiveDate: start,
            account: try AccountKey("WAfsAmvBei"),
            contra: try AccountKey("BMvaBeiCaeAfs")
        ).project(
            through: through,
            startDate: start,
            granularity: granularity,
            calendar: calendar
        )
    }
}

extension AccountingTestFlowsSuite {
    static var depreciationProjectionFlow: TestFlow {
        TestFlow(
            "accounting-depreciation-projection",
            tags: ["accounting", "depreciation"]
        ) {
            Step("depreciation starts at the first full month") {
                typealias F = DepreciationProjectionFixture

                for (start, first) in [
                    (F.day(2025, 4, 1), F.day(2025, 4, 1)),
                    (F.day(2025, 4, 2), F.day(2025, 5, 1)),
                    (F.day(2025, 12, 31), F.day(2026, 1, 1)),
                ] {
                    try Expect.equal(
                        try F.slices(cost: 1200, years: 1, start: start, through: F.day(2027, 12, 31)).first?.periodStart,
                        first,
                        "start.\(start)"
                    )
                }

                try Expect.isEmpty(
                    try F.slices(cost: 1200, years: 1, start: F.day(2025, 4, 2), through: F.day(2025, 4, 30)),
                    "start.nothing-in-a-partial-month"
                )
            }

            Step("rounding never leaves a cent, and the life ends on time") {
                typealias F = DepreciationProjectionFixture

                // 100 over 12 months is 8.333…; every cumulative total is rounded, not every month.
                let slices = try F.slices(cost: 100, years: 1, start: F.day(2025, 1, 1), through: F.day(2030, 12, 31))

                try Expect.equal(slices.count, 12, "end.month-count")
                try Expect.equal(
                    slices.map(\.depreciation).map { "\($0)" },
                    ["8.33", "8.34", "8.33", "8.33", "8.34", "8.33", "8.33", "8.34", "8.33", "8.33", "8.34", "8.33"],
                    "end.months"
                )
                try Expect.equal(slices.reduce(0) { $0 + $1.depreciation }, 100, "end.total")
                try Expect.equal(slices.last?.nbvClosing, 0, "end.book-value")
                try Expect.equal(slices.last?.periodEnd, F.day(2026, 1, 1), "end.date")
            }

            Step("depreciation stops at the residual value") {
                typealias F = DepreciationProjectionFixture

                let slices = try F.slices(cost: 1000, years: 3, residual: Percentage(20), start: F.day(2024, 1, 1), through: F.day(2030, 12, 31))

                try Expect.equal(slices.count, 36, "residual.month-count")
                try Expect.equal(slices.reduce(0) { $0 + $1.depreciation }, 800, "residual.total")
                try Expect.equal(slices.last?.nbvClosing, 200, "residual.book-value")
                try Expect.true(
                    zip(slices, slices.dropFirst()).allSatisfy {
                        $0.nbvClosing == $1.nbvOpening && $0.periodEnd == $1.periodStart
                    },
                    "residual.months-connect"
                )
            }

            Step("quarters add up to their months") {
                typealias F = DepreciationProjectionFixture

                let months = try F.slices(cost: 100, years: 1, start: F.day(2025, 1, 1), through: F.day(2025, 12, 31))
                let quarters = try F.slices(cost: 100, years: 1, start: F.day(2025, 1, 1), through: F.day(2025, 12, 31), granularity: .quarterly)

                try Expect.equal(quarters.count, 4, "quarters.count")
                try Expect.equal(quarters.reduce(0) { $0 + $1.depreciation }, 100, "quarters.total")
                try Expect.equal(quarters.last?.nbvClosing, months.last?.nbvClosing, "quarters.book-value")
            }
        }
    }
}
