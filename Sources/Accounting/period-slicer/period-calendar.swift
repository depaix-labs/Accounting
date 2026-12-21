import Foundation

/// Canonical calendar for period slicing / period labeling / anchor parsing.
/// Monday-first, ISO week semantics. The time zone is the one from the project's settings
/// (`entry { default_timezone }`): it decides on which day, and so in which period, something falls.
/// There is no default on purpose; the machine's zone must never decide that.
public func periodCalendar(
    timeZone: TimeZone,
    base: Calendar = .init(identifier: .iso8601)
) -> Calendar {
    var calendar = base
    calendar.timeZone = timeZone
    calendar.firstWeekday = 2
    calendar.minimumDaysInFirstWeek = 4
    return calendar
}

public extension Calendar {
    @inline(__always)
    func dayEnd(
        _ date: Date
    ) -> Date {
        let start = startOfDay(for: date)
        let next = self.date(
            byAdding: .day,
            value: 1,
            to: start
        )!

        return self.date(
            byAdding: .second,
            value: -1,
            to: next
        )!
    }

    @inline(__always)
    static func dayEnd(
        _ date: Date,
        calendar: Calendar
    ) -> Date {
        calendar.dayEnd(date)
    }
}
