import Accounting
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var depreciationAuditFlow: TestFlow {
        TestFlow(
            "accounting-depreciation-audit",
            tags: ["accounting", "depreciation", "audit"]
        ) {
            Step("one asset's surplus doesn't cover another's shortfall") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(secondsFromGMT: 0)!

                func day(
                    _ month: Int,
                    _ day: Int
                ) -> Date {
                    calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
                }

                func asset(
                    _ alias: String
                ) throws -> EntityKey {
                    try EntityKey(class: "objects", family: "usable", alias: EntityAlias.parse(alias))
                }

                let account = try AccountKey("WAfsAmvBei")
                let contra = try AccountKey("BMvaBeiCaeAfs")
                let over = try asset("over")
                let short = try asset("short")
                let late = try asset("late")

                func booked(
                    _ id: Int,
                    _ entity: EntityKey,
                    _ date: Date,
                    _ amount: Money
                ) -> ResolvedEntry {
                    ResolvedEntry(
                        id: id,
                        date: .absolute(date),
                        lines: [
                            ResolvedLine(entity: entity, account: account, direction: .debit, amount: amount, adjustment: nil),
                            ResolvedLine(entity: entity, account: contra, direction: .credit, amount: amount, adjustment: nil),
                        ],
                        details: nil,
                        timezone: nil,
                        metadata: [:],
                        transactionReferences: []
                    )
                }

                // 720 over three years is 20 a month.
                let config = DepreciationConfig(
                    method: .straight_line,
                    acquisitionCost: AssetAcquisitionCost(direct: 720),
                    usefulLifeYears: 3,
                    residual: .percentage(.zero),
                    effectiveDate: day(1, 1),
                    account: account,
                    contra: contra
                )
                let slices = config.project(
                    through: day(3, 31),
                    startDate: day(1, 1),
                    calendar: calendar
                )
                try Expect.equal(slices.map(\.depreciation), [20, 20, 20], "projection")

                let assets = [over, short, late]
                let report = [
                    booked(1, over, day(1, 31), 120),
                    booked(2, late, day(3, 31), 60),
                ].auditDepreciation(
                    projections: Dictionary(uniqueKeysWithValues: assets.map { ($0, slices) }),
                    configs: Dictionary(uniqueKeysWithValues: assets.map { ($0, config) }),
                    granularity: .monthly,
                    calendar: calendar,
                    tolerance: 0,
                    horizonEnd: day(4, 1),
                    dateOf: { absDate($0.date)! }
                )

                func coverage(
                    _ key: EntityKey
                ) -> [DepreciationCoverage] {
                    report.items.filter { $0.entity == key }.map(\.coverage)
                }

                try Expect.equal(coverage(over), [.none, .none, .none], "surplus-is-reported")
                try Expect.equal(coverage(short), [.none, .none, .none], "shortfall-is-reported")
                try Expect.equal(coverage(late), [.aggregateCovered, .aggregateCovered, .aggregateCovered], "quarter-end-booking-covers-its-months")
                try Expect.equal(
                    report.items.map { $0.entity.alias.string },
                    ["late", "late", "late", "over", "over", "over", "short", "short", "short"],
                    "fixed-order"
                )
            }
        }
    }
}
