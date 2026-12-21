import Foundation
import Accounting
import Position

public struct EntryCompilerPreparedTokenStream: Sendable {
    public let tokens: [EntryCompilerToken]
    public let lineMap: [Int]?
    public let spanMap: [PositionSpan]?
    public let diagnostics: [EntryCompilerLexDiagnostic]

    public init(
        tokens: [EntryCompilerToken],
        lineMap: [Int]?,
        spanMap: [PositionSpan]?,
        diagnostics: [EntryCompilerLexDiagnostic]
    ) {
        self.tokens = tokens
        self.lineMap = lineMap
        self.spanMap = spanMap
        self.diagnostics = diagnostics
    }
}

public extension EntryCompilerLexer {
    /// The tokens with the place of each one, so that every error can point at it.
    mutating func prepareTokenStream(
        filePath: String? = nil
    ) throws -> EntryCompilerPreparedTokenStream {
        let lexed = collectLexResult()

        guard !lexed.hasErrors else {
            throw EntryCompilerLexError(
                filePath: filePath,
                diagnostics: lexed.diagnostics
            )
        }

        return EntryCompilerPreparedTokenStream(
            tokens: lexed.tokens,
            lineMap: lexed.lineMap,
            spanMap: lexed.spans,
            diagnostics: lexed.diagnostics
        )
    }
}
