import Foundation
import Accounting
import Errors
import Position

public enum EntryCompilerLexDiagnosticSeverity: String, Codable, Sendable {
    case error
    case warning
}

public enum EntryCompilerLexDiagnosticKind: String, Codable, Sendable {
    case invalidCharacter
    case invalidNumberLiteral
    case unterminatedQuotedString
    case missingBlockOpeningBrace
    case unterminatedBlock
    case missingBlockClosingBrace
}

public struct EntryCompilerLexDiagnostic: CustomStringConvertible, Codable, Sendable, Hashable {
    public let severity: EntryCompilerLexDiagnosticSeverity
    public let kind: EntryCompilerLexDiagnosticKind
    public let message: String
    public let span: PositionSpan
    public let lexeme: String?

    public init(
        severity: EntryCompilerLexDiagnosticSeverity,
        kind: EntryCompilerLexDiagnosticKind,
        message: String,
        span: PositionSpan,
        lexeme: String? = nil
    ) {
        self.severity = severity
        self.kind = kind
        self.message = message
        self.span = span
        self.lexeme = lexeme
    }

    public var description: String {
        "\(severity.rawValue): \(message) at \(span.start)"
    }
}

public struct EntryCompilerLexResult: Sendable {
    public let tokens: [EntryCompilerToken]
    public let spans: [PositionSpan]
    public let diagnostics: [EntryCompilerLexDiagnostic]
    /// Of every token, in Unicode scalars from the start of the source.
    public let scalarRanges: [Range<Int>]
    /// `// …` comments, in Unicode scalars.
    public let comments: [Range<Int>]

    public init(
        tokens: [EntryCompilerToken],
        spans: [PositionSpan],
        diagnostics: [EntryCompilerLexDiagnostic],
        scalarRanges: [Range<Int>] = [],
        comments: [Range<Int>] = []
    ) {
        self.tokens = tokens
        self.spans = spans
        self.diagnostics = diagnostics
        self.scalarRanges = scalarRanges
        self.comments = comments
    }

    public var lineMap: [Int] {
        spans.map { $0.start.line }
    }

    public var hasErrors: Bool {
        diagnostics.contains { $0.severity == .error }
    }

    public func tokenIndex(
        atLine line: Int,
        column: Int
    ) -> Int? {
        spans.firstIndex { $0.contains(line: line, column: column) }
    }

    public func token(
        atLine line: Int,
        column: Int
    ) -> EntryCompilerToken? {
        guard let i = tokenIndex(atLine: line, column: column) else {
            return nil
        }

        return tokens[i]
    }
}

/// The characters of a file can't be read as `.ec`.
public struct EntryCompilerLexError: SemanticError, ErrorNamespaced, CustomStringConvertible, Sendable {
    public let filePath: String?
    public let diagnostics: [EntryCompilerLexDiagnostic]

    public init(
        filePath: String?,
        diagnostics: [EntryCompilerLexDiagnostic]
    ) {
        self.filePath = filePath
        self.diagnostics = diagnostics
    }

    public static let errorNamespace = "accounting.lexer"

    public var errorCode: String {
        "unreadable"
    }

    public var errorPresentation: ErrorPresentation {
        let file = filePath ?? "the source"
        let places = diagnostics.map {
            "\(file):\($0.span.start.line):\($0.span.start.column): \($0.message)"
        }

        return .init(
            message: "Can't read \(file).",
            reason: places.isEmpty ? nil : places.joined(separator: "\n")
        )
    }

    public var description: String {
        errorPresentation.line
    }
}
