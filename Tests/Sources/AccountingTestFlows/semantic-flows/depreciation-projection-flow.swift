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
        residual: DepreciationResidual = .percentage(.zero),
        start: Date,
        through: Date,
        disposed: Date? = nil,
        granularity: DepreciationGranularity = .monthly
    ) throws -> [DepreciationSlice] {
        try DepreciationConfig(
            .init(
                cost: cost.value,
                start: start,
                life: UsefulLife(years),
                residual: residual,
                account: AccountKey("WAfsAmvBei"),
                contra: AccountKey("BMvaBeiCaeAfs"),
                disposed: disposed
            )
        ).project(
            through: through,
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

                let slices = try F.slices(cost: 1000, years: 3, residual: .percentage(Percentage(20)), start: F.day(2024, 1, 1), through: F.day(2030, 12, 31))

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

            // belastingdienst.nl, "Hoe berekent u het bedrag van de afschrijving?" (read 2026-12-23):
            // 30.000 over 10 years with a residual value of 5.000.
            Step("the Belastingdienst example gives its published amounts") {
                typealias F = DepreciationProjectionFixture

                func slices(
                    from start: Date,
                    through: Date
                ) throws -> [DepreciationSlice] {
                    try F.slices(cost: 30000, years: 10, residual: .amount(5000), start: start, through: through)
                }

                func total(
                    _ slices: [DepreciationSlice]
                ) -> Decimal {
                    slices.reduce(0) { $0 + $1.depreciation }
                }

                let january = F.day(2025, 1, 1)
                try Expect.equal(total(try slices(from: january, through: F.day(2025, 12, 31))), 2500, "published.full-year")
                try Expect.equal(
                    total(try slices(from: F.day(2025, 10, 1), through: F.day(2025, 12, 31))),
                    625,
                    "published.first-year-from-1-october"
                )

                // The book values its two sale examples start from; the sales are in accounting-example-asset-disposal.
                try Expect.equal(try slices(from: january, through: F.day(2032, 12, 31)).last?.nbvClosing, 10000, "published.book-value-after-8-years")
                try Expect.equal(try slices(from: january, through: F.day(2036, 12, 31)).last?.nbvClosing, 5000, "published.book-value-after-12-years")
            }

            Step("the month of a disposal has no depreciation") {
                typealias F = DepreciationProjectionFixture

                // 100 a month from January.
                for (disposed, months) in [
                    (F.day(2025, 1, 31), 0),
                    (F.day(2025, 5, 1), 4),
                    (F.day(2025, 5, 31), 4),
                    (F.day(2025, 6, 1), 5),
                    (F.day(2027, 6, 1), 12),
                ] {
                    func total(_ granularity: DepreciationGranularity, through: Date) throws -> Decimal {
                        try F.slices(
                            cost: 1200,
                            years: 1,
                            start: F.day(2025, 1, 1),
                            through: through,
                            disposed: disposed,
                            granularity: granularity
                        ).reduce(0) { $0 + $1.depreciation }
                    }

                    let end = F.day(2030, 12, 31)
                    try Expect.equal(try total(.monthly, through: end), Decimal(months * 100), "disposal.months.\(disposed)")
                    try Expect.equal(try total(.quarterly, through: end), Decimal(months * 100), "disposal.quarters.\(disposed)")
                }

                // A disposal later than the horizon changes nothing yet.
                try Expect.equal(
                    try F.slices(cost: 1200, years: 1, start: F.day(2025, 1, 1), through: F.day(2025, 3, 31), disposed: F.day(2025, 9, 1)).count,
                    3,
                    "disposal.in-the-future"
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
