import Foundation
import Primitives

/// An owner's share from a day on.
public struct OwnershipState: Codable, Sendable {
    public let date: Date
    public let share: Percentage
    public let details: String?

    public init(
        date: Date,
        share: Percentage,
        details: String? = nil
    ) {
        self.date = date
        self.share = share
        self.details = details
    }
}

/// The part of what an owner gets that goes to another owner.
public struct OwnershipDivision: Codable, Sendable {
    public let owner: EntityRef
    public let share: Percentage

    public init(
        owner: EntityRef,
        share: Percentage
    ) {
        self.owner = owner
        self.share = share
    }
}

public struct OwnershipChange: Codable, Sendable {
    public let state: OwnershipState
    public let divisions: [OwnershipDivision]

    public init(
        state: OwnershipState,
        divisions: [OwnershipDivision] = []
    ) {
        self.state = state
        self.divisions = divisions
    }
}

/// The share of one owner through time: from its first day, with every later change in order.
public struct OwnershipTimeline: CodableInvariant, Sendable {
    public struct Raw: Codable, Sendable {
        public var start: OwnershipState
        public var changes: [OwnershipChange]
        public var collapses: Bool

        public init(
            start: OwnershipState,
            changes: [OwnershipChange] = [],
            collapses: Bool = false
        ) {
            self.start = start
            self.changes = changes
            self.collapses = collapses
        }
    }

    public enum Error: Swift.Error, Equatable, Sendable {
        case changeNotAfterStart(Date, start: Date)
        case twoChanges(on: Date)
        case dividedMoreThanOnce(owner: String, on: Date)
        case dividedMoreThanWhole(on: Date, total: Decimal)
        /// A collapsing owner keeps nothing, so while it has a share all of it must be divided.
        case collapsingButUndivided(on: Date, total: Decimal)
        case dividedWithoutShare(on: Date)

        public func message(
            timeZone: TimeZone
        ) -> String {
            func day(_ date: Date) -> String {
                localDateString(date, timeZone: timeZone)
            }

            return switch self {
            case .changeNotAfterStart(let date, let start):
                "The ownership change on \(day(date)) isn't after the start on \(day(start))."
            case .twoChanges(let date):
                "The ownership changes twice on \(day(date))."
            case .dividedMoreThanOnce(let owner, let date):
                "The ownership on \(day(date)) is divided to \(owner) twice."
            case .dividedMoreThanWhole(let date, let total):
                "The ownership on \(day(date)) is divided for \(total)%, more than there is."
            case .collapsingButUndivided(let date, let total):
                "A collapsing owner must divide 100% while it has a share; on \(day(date)) it divides \(total)%."
            case .dividedWithoutShare(let date):
                "A collapsing owner with a 0% share has nothing to divide on \(day(date))."
            }
        }
    }

    public let start: OwnershipState
    /// In order of date.
    public let changes: [OwnershipChange]
    /// Whether everything this owner gets goes to the others. Once its share is 0% it is over.
    public let collapses: Bool

    public var raw: Raw {
        .init(start: start, changes: changes, collapses: collapses)
    }

    public init(_ raw: Raw) throws(Error) {
        let changes = raw.changes.sorted { $0.state.date < $1.state.date }
        var previous: Date?

        if raw.collapses, raw.start.share != .zero {
            throw .collapsingButUndivided(on: raw.start.date, total: 0)
        }

        for change in changes {
            let date = change.state.date

            guard date > raw.start.date else {
                throw .changeNotAfterStart(date, start: raw.start.date)
            }

            guard date != previous else {
                throw .twoChanges(on: date)
            }
            previous = date

            var owners: Set<String> = []
            for division in change.divisions where !owners.insert(division.owner.printable).inserted {
                throw .dividedMoreThanOnce(owner: division.owner.printable, on: date)
            }

            let total = change.divisions.map(\.share).total

            guard total <= 100 else {
                throw .dividedMoreThanWhole(on: date, total: total)
            }

            if raw.collapses {
                if change.state.share == .zero {
                    guard change.divisions.isEmpty else {
                        throw .dividedWithoutShare(on: date)
                    }
                } else if total != 100 {
                    throw .collapsingButUndivided(on: date, total: total)
                }
            }
        }

        self.start = raw.start
        self.changes = changes
        self.collapses = raw.collapses
    }

    public init(
        start: OwnershipState,
        changes: [OwnershipChange] = [],
        collapses: Bool = false
    ) throws(Error) {
        try self.init(.init(start: start, changes: changes, collapses: collapses))
    }

    /// The days on which the share starts or changes.
    public var dates: [Date] {
        [start.date] + changes.map(\.state.date)
    }

    /// Nil before the first day.
    public func state(
        on date: Date
    ) -> OwnershipState? {
        guard date >= start.date else {
            return nil
        }

        return change(on: date)?.state ?? start
    }

    /// 0% before the first day.
    public func share(
        on date: Date
    ) -> Percentage {
        state(on: date)?.share ?? .zero
    }

    public func change(
        on date: Date
    ) -> OwnershipChange? {
        changes.last { $0.state.date <= date }
    }

    /// The division in force on `date`. Once a share has ended (0%, so no division of its own) its
    /// last division still applies to what was booked before, or that balance would be stranded.
    public func divisions(
        on date: Date
    ) -> [OwnershipDivision] {
        guard let current = change(on: date) else {
            return []
        }

        guard current.state.share == .zero, current.divisions.isEmpty else {
            return current.divisions
        }

        return changes.last {
            $0.state.date < current.state.date && !$0.divisions.isEmpty
        }?.divisions ?? []
    }
}

/// An owner's share on one day.
public struct OwnershipSlice: Sendable {
    public let entityId: Int
    public let share: Percentage

    public init(
        entityId: Int,
        share: Percentage
    ) {
        self.entityId = entityId
        self.share = share
    }
}
