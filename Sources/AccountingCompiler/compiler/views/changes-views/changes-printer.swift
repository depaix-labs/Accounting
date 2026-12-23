import Accounting
import Foundation

public enum ChangesPrinter {
    public static func renderText(
        _ changes: [LinkedChange],
        timeZone: TimeZone
    ) -> String {
        guard !changes.isEmpty else {
            return "No changes."
        }

        return changes.map { change in
            let state = change.isOpen ? " (open)" : ""
            var lines = [
                "\(change.id)  \(localDateString(change.date, timeZone: timeZone))  \(change.kind.rawValue)\(state)",
            ]

            lines += change.details
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { "    \($0)" }

            func list(_ name: String, _ values: [String]) {
                if !values.isEmpty {
                    lines.append("    \(name): \(values.joined(separator: ", "))")
                }
            }

            list("entries", change.entries.map(String.init))
            list("transactions", change.transactions.map { "\($0.id)" })
            list("entities", change.entities.map { $0.identifier(displaying: .fullchain) })
            list("follows", change.follows.map(String.init))
            list("resolves", change.resolves.map(String.init))
            list("resolved by", change.resolvedBy.map(String.init))

            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }
}
