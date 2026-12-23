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
        var id: Int?
        var date: Date?
        var kind: ChangeKind?
        var details: String?
        var references: [String: [Int]] = [:]
        var entities: [EntityRef] = []

        for item in node.all("change_item") {
            if let value = item.field("id") {
                guard id == nil else { throw syntax.fail("A change has one id.", at: item) }
                id = try ECValues.integer(value, in: syntax)
            } else if let value = item.child("date_value") {
                guard date == nil else { throw syntax.fail("A change has one date.", at: item) }
                date = try ECValues.date(value, timeZone: timeZone, in: syntax)
            } else if let value = item.field("kind") {
                guard kind == nil else { throw syntax.fail("A change has one kind.", at: item) }
                guard let parsed = ChangeKind(rawValue: value.text ?? "") else {
                    throw syntax.fail(
                        "Expected \(ChangeKind.allCases.map(\.rawValue).joined(separator: ", ")), but found '\(value.text ?? "")'.",
                        at: value
                    )
                }
                kind = parsed
            } else if let value = item.child("free_text") {
                let (keyword, text) = ECValues.freeText(value)
                guard keyword == "details" else {
                    throw syntax.fail("Expected details, but found '\(keyword)'.", at: value)
                }
                guard details == nil else { throw syntax.fail("A change has one details block.", at: value) }
                details = text
            } else if let block = item.child("references"), let name = block.field("name")?.text {
                references[name, default: []] += try block.fields("id").map { try ECValues.integer($0, in: syntax) }
            } else if let block = item.child("entity_references") {
                entities += try block.all("entity_ref").map { try ECValues.entity($0, in: syntax) }
            }
        }

        guard let id else { throw syntax.fail("A change needs an id.", at: node) }
        guard let date else { throw syntax.fail("A change needs a date.", at: node) }
        guard let kind else { throw syntax.fail("A change needs a kind.", at: node) }
        guard let details, !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw syntax.fail("A change needs details that say why.", at: node)
        }

        return Change(
            id: id,
            date: date,
            kind: kind,
            details: details,
            entries: references["entries"] ?? [],
            transactions: references["transactions"] ?? [],
            entities: entities,
            follows: references["follows"] ?? [],
            resolves: references["resolves"] ?? [],
            location: syntax.position(node)
        )
    }
}
