import Foundation

public enum DepreciationAuditHorizonError: Error, Equatable, Sendable {
    case noEntries
}

public enum DepreciationAuditHorizon {
    /// The end of the month of the last entry. Without entries there is none; it is never today's month.
    public static func endOfMonth(
        using entries: [LinkedEntry],
        calendar: Calendar
    ) throws -> Date {
        guard let latest = entries.map(\.date).max() else {
            throw DepreciationAuditHorizonError.noEntries
        }

        return endOfMonth(containing: latest, calendar: calendar)
    }

    // new for going past entries end?
    public static func endOfMonth(
        containing date: Date,
        calendar: Calendar
    ) -> Date {
        let startOfMonth = calendar.date(
            from: calendar.dateComponents([.year, .month], from: date)
        )!
        let nextMonth = calendar.date(
            byAdding: DateComponents(month: 1),
            to: startOfMonth
        )!
        return calendar.date(byAdding: .day, value: -1, to: nextMonth)!
    }
}
