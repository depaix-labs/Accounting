import Accounting
import Errors
import Foundation
import Position

/// What can't be read in a `.ec` file, and where.
public enum ParserError: SemanticError, ErrorNamespaced, CustomStringConvertible {
    case invalid(String, at: Position)

    public static let errorNamespace = "accounting.parser"

    public var errorCode: String {
        "invalid"
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .invalid(let message, let location):
            .init(
                message: message,
                reason: "In \(location)."
            )
        }
    }

    public var description: String {
        errorPresentation.line
    }
}
