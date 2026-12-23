import Accounting
import Foundation

/// One change or issue: a heading, the details and what it refers to.
enum RecordText {
    static func render(
        id: Int,
        date: Date,
        kind: String,
        details: String,
        lists: [(name: String, values: [String])],
        timeZone: TimeZone
    ) -> String {
        var lines = ["\(id)  \(localDateString(date, timeZone: timeZone))  \(kind)"]

        lines += details
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { "    \($0)" }

        for list in lists where !list.values.isEmpty {
            lines.append("    \(list.name): \(list.values.joined(separator: ", "))")
        }

        return lines.joined(separator: "\n")
    }
}
