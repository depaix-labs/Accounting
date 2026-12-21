import Accounting
import Foundation

public enum WinstSource: Sendable, CustomStringConvertible {
    case postedAOW
    case slices(asOf: Date, timeZone: TimeZone)
    /// Ownership changed on these dates, within the period.
    case changing([Date], timeZone: TimeZone)

    public var description: String {
        switch self {
        case .postedAOW:
            "posted AOW"

        case .slices(let date, let timeZone):
            "ownership % slices as of \(localDateString(date, timeZone: timeZone))"

        case .changing(let dates, let timeZone):
            "ownership % on each date (changed on \(dates.map { localDateString($0, timeZone: timeZone) }.joined(separator: ", ")))"
        }
    }
}
