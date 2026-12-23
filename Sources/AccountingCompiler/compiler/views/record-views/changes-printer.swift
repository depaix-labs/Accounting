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
            RecordText.render(
                id: change.id,
                date: change.date,
                kind: change.kind.rawValue,
                details: change.details,
                lists: [
                    ("entries", change.entries.map(String.init)),
                    ("transactions", change.transactions.map { "\($0.id)" }),
                    ("entities", change.entities.map { $0.identifier(displaying: .fullchain) }),
                    ("follows", change.follows.map(String.init)),
                    ("resolves issues", change.resolves.map(String.init)),
                ],
                timeZone: timeZone
            )
        }
        .joined(separator: "\n\n")
    }
}
