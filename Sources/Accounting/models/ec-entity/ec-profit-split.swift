import Foundation

/// Which day's ownership divides a profit. Declared in the settings:
///
///     statement_data { equity { profit_split = by_date } }
public enum ProfitSplitRule: String, Codable, Sendable, CaseIterable {
    /// The shares on the day the profit was booked. The default.
    case by_date
    /// The shares on 31 December, for all profit of that year.
    case year_end
}

/// A profit in absolute amounts per owner; the relative shares follow from them.
/// Amounts are ledger amounts: a profit is a credit, so it is negative.
public struct ProfitSplit: Sendable, Equatable {
    /// What wasn't owned by anyone on its day is under `nil`.
    public let amounts: [Int?: Decimal]
    /// The ownership changes between the first and the last profit in this split.
    public let changes: [Date]
    /// The last day whose ownership was used; nil when there was no profit.
    public let asOf: Date?
    public let timeZone: TimeZone

    public var total: Decimal {
        amounts.values.reduce(0, +)
    }

    /// An owner's part of the total, 0...1; nil when there is nothing to divide.
    public func share(
        of owner: Int
    ) -> Decimal? {
        total == 0 ? nil : (amounts[owner] ?? 0) / total
    }
}

public extension EntityStore {
    /// Divides booked profits over the owners.
    func split(
        _ profits: [(date: Date, amount: Decimal)],
        rule: ProfitSplitRule,
        calendar: Calendar
    ) -> ProfitSplit {
        let changes = Set(
            byFull.values.flatMap { entity in
                entity.ownerEquity.map {
                    [$0.initial.date] + $0.changes.map(\.date)
                } ?? []
            }
        ).sorted()

        func shareDate(
            _ date: Date
        ) -> Date {
            switch rule {
            case .by_date:
                return date

            case .year_end:
                let year = calendar.dateInterval(of: .year, for: date)
                return year?.end.addingTimeInterval(-1) ?? date
            }
        }

        // Ownership is constant between two changes, so add up per interval before dividing.
        var intervals: [Int: (date: Date, amount: Decimal)] = [:]

        for profit in profits where profit.amount != 0 {
            let date = shareDate(profit.date)
            let interval = changes.prefix { $0 <= date }.count
            let amount = intervals[interval]?.amount ?? 0

            intervals[interval] = (
                max(date, intervals[interval]?.date ?? date),
                amount + profit.amount
            )
        }

        var amounts: [Int?: Decimal] = [:]

        for (date, amount) in intervals.values {
            let slices = ownershipSlices(asOf: date)

            guard !slices.isEmpty else {
                amounts[nil, default: 0] += amount
                continue
            }

            for slice in slices where slice.percent != 0 {
                amounts[slice.entityId, default: 0] += amount * slice.percent
            }
        }

        let used = intervals.keys.sorted()

        return ProfitSplit(
            amounts: amounts,
            changes: used.isEmpty ? [] : Array(changes[used[0]..<used[used.count - 1]]),
            asOf: used.last.flatMap { intervals[$0]?.date },
            timeZone: calendar.timeZone
        )
    }

    /// An owner that `collapses` is over once its share is 0%: nothing can be booked on it from then on.
    func assertCollapsedOwnersUnused(
        in entries: [ResolvedEntry],
        timeZone: TimeZone
    ) throws {
        let collapsing = byFull.filter {
            $0.value.collapses == true && $0.value.ownerEquity != nil
        }

        guard !collapsing.isEmpty else {
            return
        }

        var uses: [CollapsedOwnerError.Use] = []

        for entry in entries {
            guard let date = absDate(entry.date) else {
                continue
            }

            for owner in Set(entry.lines.map(\.entity)) {
                guard let equity = collapsing[owner]?.ownerEquity,
                      date < equity.initial.date || equity.percentage(on: date) == 0 else {
                    continue
                }

                uses.append(
                    .init(
                        entry: entry.id,
                        owner: owner.identifier(displaying: .fullchain),
                        date: localDateString(date, timeZone: timeZone)
                    )
                )
            }
        }

        guard uses.isEmpty else {
            throw CollapsedOwnerError(uses: uses)
        }
    }
}

public struct CollapsedOwnerError: LocalizedError, Sendable, Equatable {
    public struct Use: Sendable, Equatable {
        public let entry: Int?
        public let owner: String
        public let date: String
    }

    public let uses: [Use]

    public var errorDescription: String? {
        "Booked on an owner that has a 0% share on that day:\n" + uses.map {
            "  entry \($0.entry.map(String.init) ?? "(no id)") on \($0.date): \($0.owner)"
        }.joined(separator: "\n")
    }
}
