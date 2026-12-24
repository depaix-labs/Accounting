import AccountingParsers
import Position
import Syntax

/// Canonical lexical classifications for the existing EntryCompiler language.
/// No accounting parsing, compilation, or rendering occurs in this adapter.
public enum EntryCompilerSyntax {
    public enum Kind: String, SyntaxKind {
        case keyword
        case identifier
        case account
        case entity
        case number
        case string
        case date
        case punctuation
        case comment
    }

    public static func language() throws -> SyntaxLanguage<Kind> {
        try SyntaxLanguage(id: "ec", definitions: [
            .init(kind: .keyword, role: .keyword),
            .init(kind: .identifier, role: .identifier),
            .init(kind: .account, roles: [.identifier, .reference]),
            .init(kind: .entity, roles: [.identifier, .reference]),
            .init(kind: .number, role: .number),
            .init(kind: .string, role: .string),
            .init(kind: .date, roles: [.string, .custom("date")]),
            .init(kind: .punctuation, role: .punctuation),
            .init(kind: .comment, role: .comment),
        ])
    }

    public static func document(
        source: String,
        flavor: EntryCompilerLexingFlavor,
        sourceID: String? = nil
    ) throws -> SyntaxDocument {
        let map = Position.TextMap(source: source)
        let lexed = ECTokenizer.tokenize(source, flavor: flavor)
        var captures: [(Int, SyntaxCapture)] = try lexed.comments.map { ($0.lowerBound, try capture(.comment, scalars: $0, map: map)) }

        for (token, scalars) in zip(lexed.tokens, lexed.scalarRanges) {
            guard let kind = kind(for: token) else { continue }
            captures.append((scalars.lowerBound, try capture(kind, scalars: scalars, map: map)))
        }

        return try SyntaxDocument(
            source: source,
            vocabularies: [language().vocabulary()],
            captures: captures.sorted { $0.0 < $1.0 }.map(\.1),
            sourceID: sourceID
        )
    }

    private static func capture(
        _ kind: Kind,
        scalars: Range<Int>,
        map: Position.TextMap
    ) throws -> SyntaxCapture {
        let start = try map.convert(
            Position.Offset<Position.Unit.UTF32>(scalars.lowerBound),
            to: Position.Unit.UTF8.self
        )
        let end = try map.convert(
            Position.Offset<Position.Unit.UTF32>(scalars.upperBound),
            to: Position.Unit.UTF8.self
        )
        return try SyntaxCapture(
            language: "ec",
            kind: kind,
            segments: [SyntaxSourceRange(start: start, end: end)],
            layer: .lexical
        )
    }

    private static func kind(for token: EntryCompilerToken) -> Kind? {
        switch token {
        case .keyword: .keyword
        case .ident: .identifier
        case .account: .account
        case .entity: .entity
        case .number: .number
        case .string: .string
        case .dateLiteral: .date
        case .lBrace, .rBrace, .lPar, .rPar, .arrow, .dot, .equals, .comma, .semicolon, .hash:
            .punctuation
        case .eof: nil
        }
    }
}
