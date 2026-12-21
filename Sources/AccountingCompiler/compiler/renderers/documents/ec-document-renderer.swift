import Accounting
import Foundation
public enum ECDocumentRenderer {
    /// Dates are shown in `timeZone`, the zone of the books.
    public static func renderHTML(
        _ document: ECDocument,
        timeZone: TimeZone
    ) throws -> String {
        switch document.kind {
        case .declaration_of_truthfulness:
            return try renderTruthfulness(document, timeZone: timeZone)

        case .discrepancy_statement:
            return try renderDiscrepancyStatement(document, timeZone: timeZone)

        case .generic:
            return try renderGenericDocument(document, timeZone: timeZone)
        }
    }
}
