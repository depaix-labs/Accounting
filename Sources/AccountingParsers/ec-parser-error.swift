import Accounting
import Errors
import Foundation
import Position

public enum ParserError: SemanticError, ErrorNamespaced, CustomStringConvertible {
    case unexpectedToken(EntryCompilerToken, expected: String, at: Position)
    case unterminatedBlock(Position)
    /// It can be read, but it can't be right.
    case invalid(String, at: Position)
    case deprecatedPathSegment(segment: String, suggestion: String, at: Position)

    public static let errorNamespace = "accounting.parser"

    public var errorCode: String {
        switch self {
        case .unexpectedToken: "unexpected_token"
        case .unterminatedBlock: "unterminated_block"
        case .invalid: "invalid"
        case .deprecatedPathSegment: "deprecated_path"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .unexpectedToken(let token, let expected, let location):
            .init(
                message: "Expected \(expected), but found \(token.written).",
                reason: "In \(location)."
            )

        case .unterminatedBlock(let location):
            .init(
                message: "A block isn't closed.",
                reason: "It starts in \(location).",
                recoverySuggestion: "Add the missing }."
            )

        case .invalid(let message, let location):
            .init(
                message: message,
                reason: "In \(location)."
            )

        case .deprecatedPathSegment(let segment, let suggestion, let location):
            .init(
                message: "\(segment) is no longer used.",
                reason: "In \(location).",
                recoverySuggestion: "Write \(suggestion)."
            )
        }
    }

    public var description: String {
        errorPresentation.line
    }
}

extension EntryCompilerToken {
    /// The token as it stands in the file.
    var written: String {
        switch self {
        case .keyword(let text), .ident(let text), .account(let text), .entity(let text), .dateLiteral(let text):
            "'\(text)'"
        case .number(let value): "'\(value)'"
        case .string(let text): "the text '\(text.prefix(40))'"
        case .lBrace: "'{'"
        case .rBrace: "'}'"
        case .lPar: "'('"
        case .rPar: "')'"
        case .arrow: "'->'"
        case .dot: "'.'"
        case .equals: "'='"
        case .comma: "','"
        case .hash: "'#'"
        case .eof: "the end of the file"
        }
    }
}
