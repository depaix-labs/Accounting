import Accounting
import Foundation
import GrammarParsing
import Position

/// The fields a `change` and an `issue` share, each checked to be there once.
struct ECRecordFields<Kind: RawRepresentable & CaseIterable> where Kind.RawValue == String {
    typealias Node = GrammarParser.Node

    let id: Int
    let date: Date
    let kind: Kind
    let details: String
    let entities: [EntityRef]
    private let references: [String: [Int]]

    func references(_ name: String) -> [Int] {
        references[name] ?? []
    }

    /// - Parameter name: `change` or `issue`, as in the grammar.
    init(
        _ node: Node,
        name: String,
        timeZone: TimeZone,
        in syntax: ECSyntax
    ) throws {
        let record = "\(name == "issue" ? "An" : "A") \(name)"
        var id: Int?
        var date: Date?
        var kind: Kind?
        var details: String?
        var references: [String: [Int]] = [:]
        var entities: [EntityRef] = []

        for item in node.all("\(name)_item") {
            if let value = item.field("id") {
                guard id == nil else { throw syntax.fail("\(record) has one id.", at: item) }
                id = try ECValues.integer(value, in: syntax)
            } else if let value = item.child("date_value") {
                guard date == nil else { throw syntax.fail("\(record) has one date.", at: item) }
                date = try ECValues.date(value, timeZone: timeZone, in: syntax)
            } else if let value = item.field("kind") {
                guard kind == nil else { throw syntax.fail("\(record) has one kind.", at: item) }
                guard let parsed = Kind(rawValue: value.text ?? "") else {
                    throw syntax.fail(
                        "Expected \(Kind.allCases.map(\.rawValue).joined(separator: ", ")), but found '\(value.text ?? "")'.",
                        at: value
                    )
                }
                kind = parsed
            } else if let value = item.child("free_text") {
                let (keyword, text) = ECValues.freeText(value)
                guard keyword == "details" else {
                    throw syntax.fail("Expected details, but found '\(keyword)'.", at: value)
                }
                guard details == nil else { throw syntax.fail("\(record) has one details block.", at: value) }
                details = text
            } else if let block = item.child("references"), let list = block.field("name")?.text {
                references[list, default: []] += try block.fields("id").map { try ECValues.integer($0, in: syntax) }
            } else if let block = item.child("resolves") {
                references["resolves", default: []] += try block.fields("id").map { try ECValues.integer($0, in: syntax) }
            } else if let block = item.child("entity_references") {
                entities += try block.all("entity_ref").map { try ECValues.entity($0, in: syntax) }
            }
        }

        guard let id else { throw syntax.fail("\(record) needs an id.", at: node) }
        guard let date else { throw syntax.fail("\(record) needs a date.", at: node) }
        guard let kind else { throw syntax.fail("\(record) needs a kind.", at: node) }
        guard let details, !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw syntax.fail("\(record) needs details that say why.", at: node)
        }

        self.id = id
        self.date = date
        self.kind = kind
        self.details = details
        self.entities = entities
        self.references = references
    }
}
