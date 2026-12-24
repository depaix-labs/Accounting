import Accounting
import Foundation
import GrammarParsing
import Position

/// The fields a `change` and an `issue` share. The grammar has checked that each is there once.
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

    /// - Parameter name: `change` or `issue`, for the errors.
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

        for item in node.children {
            switch item.field ?? item.name {
            case "id":
                id = try ECValues.integer(item, in: syntax)
            case "date_value":
                date = try ECValues.date(item, timeZone: timeZone, in: syntax)
            case "kind":
                guard let parsed = Kind(rawValue: item.text ?? "") else {
                    throw syntax.fail(
                        "Expected \(Kind.allCases.map(\.rawValue).joined(separator: ", ")), but found '\(item.text ?? "")'.",
                        at: item
                    )
                }
                kind = parsed
            case "free_text":
                let (keyword, text) = ECValues.freeText(item)
                guard keyword == "details" else {
                    throw syntax.fail("Expected details, but found '\(keyword)'.", at: item)
                }
                details = text
            case "references":
                references[item.field("name")?.text ?? "", default: []] += try item.fields("id").map { try ECValues.integer($0, in: syntax) }
            case "resolves":
                references["resolves", default: []] += try item.fields("id").map { try ECValues.integer($0, in: syntax) }
            case "entity_references":
                entities += try item.all("entity_ref").map { try ECValues.entity($0, in: syntax) }
            default:
                continue
            }
        }

        guard let id, let date, let kind else {
            throw syntax.fail("\(record) needs an id, a date and a kind.", at: node)
        }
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
