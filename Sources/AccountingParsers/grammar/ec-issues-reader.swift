import Accounting
import Foundation
import GrammarParsing
import Position

/// Reads `issues/**.ec` with `ECGrammar.issues()`. Dates are in the zone of the books.
public struct ECIssuesReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.issues())
    }

    public let timeZone: TimeZone

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> [Issue] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        return try root.all("issue").map { try issue($0, in: syntax) }
    }

    private func issue(_ node: Node, in syntax: ECSyntax) throws -> Issue {
        let fields = try ECRecordFields<IssueKind>(node, name: "issue", timeZone: timeZone, in: syntax)

        return Issue(
            id: fields.id,
            date: fields.date,
            kind: fields.kind,
            details: fields.details,
            entries: fields.references("entries"),
            transactions: fields.references("transactions"),
            entities: fields.entities,
            changes: fields.references("changes"),
            location: syntax.position(node)
        )
    }
}
