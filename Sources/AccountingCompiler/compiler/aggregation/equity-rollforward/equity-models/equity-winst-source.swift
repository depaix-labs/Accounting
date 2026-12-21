import Accounting
import Foundation

public enum WinstSource: Sendable, CustomStringConvertible {
    case postedAOW
    case slices(asOf: Date)
    /// Ownership changed on these dates, within the period.
    case changing([Date])
    public var description: String {
        switch self {
        case .postedAOW: return "posted AOW"
        case .slices(let d):
            let df = DateFormatter(); df.locale = Locale(identifier: "nl_NL"); df.dateFormat = "yyyy-MM-dd"
            return "ownership % slices as of \(df.string(from: d))"
        case .changing(let dates):
            let df = DateFormatter(); df.locale = Locale(identifier: "nl_NL"); df.dateFormat = "yyyy-MM-dd"
            return "ownership % on each date (changed on \(dates.map(df.string).joined(separator: ", ")))"
        }
    }
}
