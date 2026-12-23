import Foundation

public enum DepreciationGranularity: String, Codable, Sendable {
    case monthly, quarterly

    var stepMonths: Int {
        self == .monthly ? 1 : 3
    }
}

public struct DepreciationSlice: Codable, Sendable {
    public let periodStart: Date
    public let periodEnd: Date
    public let depreciation: Decimal
    public let nbvOpening: Decimal
    public let nbvClosing: Decimal
}

public extension DepreciationConfig {
    /// The depreciation per whole month (or quarter) from the first full month through `endDate`,
    /// or through the last full month before the disposal.
    func project(
        through endDate: Date,
        granularity: DepreciationGranularity = .monthly,
        calendar: Calendar
    ) -> [DepreciationSlice] {
        guard base > 0 else {
            return []
        }

        let horizon = depExclusiveHorizonEnd(
            for: endDate,
            calendar: calendar
        )
        let disposal = disposed.map {
            depMonthStart(for: $0, calendar: calendar)
        }
        let hardStop = min(horizon, disposal ?? horizon)

        let monthlySlices = depBuildStraightLineMonthlySlices(
            start: depFirstFullMonth(from: start, calendar: calendar),
            hardStop: hardStop,
            lifeMonths: life.months,
            acquisitionCost: cost,
            residualAmount: residualAmount,
            depreciableBase: base,
            calendar: calendar
        )

        switch granularity {
        case .monthly:
            return monthlySlices

        case .quarterly:
            return depAggregateMonthlySlicesIntoQuarterly(
                monthlySlices,
                hardStop: hardStop,
                closed: disposal.map { $0 <= horizon } ?? false
            )
        }
    }

    /// Everything that was written off when the asset was disposed of; nil when it wasn't.
    func accumulatedAtDisposal(
        calendar: Calendar
    ) -> Decimal? {
        disposed.map {
            project(through: $0, calendar: calendar).reduce(0) {
                $0 + $1.depreciation
            }
        }
    }
}

@inline(__always)
private func depMonthStart(
    for date: Date,
    calendar: Calendar
) -> Date {
    calendar.date(
        from: calendar.dateComponents([.year, .month], from: date)
    )!
}

@inline(__always)
private func depExclusiveHorizonEnd(
    for inclusiveEndDate: Date,
    calendar: Calendar
) -> Date {
    let startOfMonth = depMonthStart(
        for: inclusiveEndDate,
        calendar: calendar
    )

    return calendar.date(
        byAdding: .month,
        value: 1,
        to: startOfMonth
    )!
}

/// Taken into use on the first, a month counts in full; later in the month, the next is the first.
private func depFirstFullMonth(
    from start: Date,
    calendar: Calendar
) -> Date {
    let monthStart = depMonthStart(for: start, calendar: calendar)

    guard calendar.component(.day, from: start) != 1 else {
        return monthStart
    }

    return calendar.date(byAdding: .month, value: 1, to: monthStart)!
}

private func depBuildStraightLineMonthlySlices(
    start: Date,
    hardStop: Date,
    lifeMonths: Int,
    acquisitionCost: Decimal,
    residualAmount: Decimal,
    depreciableBase: Decimal,
    calendar: Calendar
) -> [DepreciationSlice] {
    var slices: [DepreciationSlice] = []
    slices.reserveCapacity(lifeMonths)

    var previousCumulative = Decimal.zero

    for monthIndex in 1...lifeMonths {
        guard let periodStart = calendar.date(
            byAdding: .month,
            value: monthIndex - 1,
            to: start
        ) else {
            break
        }

        if periodStart >= hardStop {
            break
        }

        guard let periodEnd = calendar.date(
            byAdding: .month,
            value: 1,
            to: periodStart
        ) else {
            break
        }

        if periodEnd > hardStop {
            break
        }

        let currentCumulative = Money.round(
            depreciableBase * Decimal(monthIndex) / Decimal(lifeMonths)
        )

        let depreciation = Money.round(
            currentCumulative - previousCumulative
        )

        let nbvOpening = Money.round(
            acquisitionCost - previousCumulative
        )

        let nbvClosing = max(
            residualAmount,
            Money.round(acquisitionCost - currentCumulative)
        )

        slices.append(
            .init(
                periodStart: periodStart,
                periodEnd: periodEnd,
                depreciation: depreciation,
                nbvOpening: nbvOpening,
                nbvClosing: nbvClosing
            )
        )

        previousCumulative = currentCumulative
    }

    return slices
}

private func depAggregateMonthlySlicesIntoQuarterly(
    _ monthlySlices: [DepreciationSlice],
    hardStop: Date,
    closed: Bool
) -> [DepreciationSlice] {
    guard closed || monthlySlices.count >= 3 else {
        return []
    }

    var out: [DepreciationSlice] = []
    out.reserveCapacity(monthlySlices.count / 3)

    var index = 0

    while index + 2 < monthlySlices.count {
        let bucket = Array(monthlySlices[index..<(index + 3)])
        let start = bucket[0].periodStart
        let end = bucket[2].periodEnd

        if end > hardStop {
            break
        }

        let depreciation = Money.round(
            bucket.reduce(Decimal.zero) { partial, slice in
                partial + slice.depreciation
            }
        )

        out.append(
            .init(
                periodStart: start,
                periodEnd: end,
                depreciation: depreciation,
                nbvOpening: bucket[0].nbvOpening,
                nbvClosing: bucket[2].nbvClosing
            )
        )

        index += 3
    }

    // After a disposal no month follows that would complete the last quarter.
    if closed, index < monthlySlices.count {
        let rest = monthlySlices[index...]

        out.append(
            .init(
                periodStart: rest[index].periodStart,
                periodEnd: rest[rest.endIndex - 1].periodEnd,
                depreciation: Money.round(
                    rest.reduce(Decimal.zero) { $0 + $1.depreciation }
                ),
                nbvOpening: rest[index].nbvOpening,
                nbvClosing: rest[rest.endIndex - 1].nbvClosing
            )
        )
    }

    return out
}
