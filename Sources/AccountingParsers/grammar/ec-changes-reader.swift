import Accounting
import Foundation
import GrammarParsing
import Position

/// Reads `changes/**.ec` with `ECGrammar.changes()`. Dates are in the zone of the books.
public struct ECChangesReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.changes())
    }

    public let timeZone: TimeZone

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> [Change] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        return try root.all("change").map { try change($0, in: syntax) }
    }

    private func change(_ node: Node, in syntax: ECSyntax) throws -> Change {
        let fields = try ECRecordFields<ChangeKind>(node, name: "change", timeZone: timeZone, in: syntax)

        return Change(
            id: fields.id,
            date: fields.date,
            kind: fields.kind,
            details: fields.details,
            entries: fields.references("entries"),
            transactions: fields.references("transactions"),
            entities: fields.entities,
            follows: fields.references("follows"),
            resolves: fields.references("resolves"),
            location: syntax.position(node)
        )
    }
}
