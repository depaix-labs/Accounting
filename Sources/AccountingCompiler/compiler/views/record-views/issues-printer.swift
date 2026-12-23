import Accounting
import Foundation

public enum IssuesPrinter {
    public static func renderText(
        _ issues: [LinkedIssue],
        timeZone: TimeZone
    ) -> String {
        guard !issues.isEmpty else {
            return "No issues."
        }

        return issues.map { issue in
            RecordText.render(
                id: issue.id,
                date: issue.date,
                kind: issue.kind.rawValue + (issue.isOpen ? " (open)" : " (resolved)"),
                details: issue.details,
                lists: [
                    ("entries", issue.entries.map(String.init)),
                    ("transactions", issue.transactions.map { "\($0.id)" }),
                    ("entities", issue.entities.map { $0.identifier(displaying: .fullchain) }),
                    ("changes", issue.changes.map(String.init)),
                    ("resolved by changes", issue.resolvedBy.map(String.init)),
                ],
                timeZone: timeZone
            )
        }
        .joined(separator: "\n\n")
    }
}
