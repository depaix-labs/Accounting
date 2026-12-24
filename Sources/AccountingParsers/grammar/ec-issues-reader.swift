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
        let checks = try node.all("check").map { block in
            guard fields.kind == .discrepancy else {
                throw syntax.fail("Only a discrepancy has a check.", at: block)
            }
            return try check(block, in: syntax)
        }

        return Issue(
            id: fields.id,
            date: fields.date,
            kind: fields.kind,
            details: fields.details,
            entries: fields.references("entries"),
            transactions: fields.references("transactions"),
            entities: fields.entities,
            changes: fields.references("changes"),
            checks: checks,
            location: syntax.position(node)
        )
    }

    private func check(_ node: Node, in syntax: ECSyntax) throws -> FigureCheck {
        func one(_ member: Node?, _ name: String) throws -> Node {
            guard let member else { throw syntax.fail("A check needs \(name).", at: node) }
            return member
        }

        let name = try one(node.field("figure"), "a figure")
        guard let figure = Figure(rawValue: name.text ?? "") else {
            throw syntax.fail("There is no figure '\(name.text ?? "")'; `ec figures` lists them.", at: name)
        }

        let owners = node.all("entity_ref")
        guard owners.isEmpty || figure.hasOwners else {
            throw syntax.fail("\(figure.rawValue) isn't divided over the owners.", at: owners[0])
        }

        let block = try one(node.child("check_period"), "a period")
        var parts: [String: Int] = [:]
        for (unit, value) in block.settings {
            parts[unit] = try ECValues.integer(value, in: syntax)
        }
        guard let year = parts["year"] else { throw syntax.fail("A period needs a year.", at: block) }
        guard let period = FigurePeriod(year: year, quarter: parts["quarter"], month: parts["month"]) else {
            throw syntax.fail("A period is a year, with a quarter from 1 to 4 or a month from 1 to 12.", at: block)
        }
        guard figure.periods.contains(period.kind) else {
            throw syntax.fail(
                "\(figure.rawValue) exists per \(figure.periods.map(\.rawValue).joined(separator: " or ")), not for \(period).",
                at: block
            )
        }

        let against = try self.against(try one(node.child("against"), "against"), figure: figure, in: syntax)

        let written = try one(node.child("signed_amount"), "a difference")
        let difference = try signed(written, in: syntax)
        guard difference != 0 else {
            throw syntax.fail("A difference of 0 isn't a discrepancy.", at: written)
        }

        return FigureCheck(figure: figure, owner: try owners.first.map { try ECValues.entity($0, in: syntax) }, period: period, against: against, difference: difference)
    }

    private func against(
        _ node: Node,
        figure: Figure,
        in syntax: ECSyntax
    ) throws -> FigureCheck.Against {
        if let word = node.field("calculation") {
            guard word.text == "calculation" else {
                throw syntax.fail("Expected calculation or { source = \"…\" amount = … }, but found '\(word.text ?? "")'.", at: word)
            }
            guard figure.isCalculated else {
                throw syntax.fail(
                    "\(figure.rawValue) has no calculation of its own; compare it with { source = \"…\" amount = … }.",
                    at: word
                )
            }
            return .calculation
        }

        let stated = node.all("stated")
        let sources = stated.compactMap { $0.field("source") }
        let amounts = stated.compactMap { $0.child("signed_amount") }
        guard sources.count == 1, amounts.count == 1 else {
            throw syntax.fail("Expected one source and one amount.", at: node)
        }
        let source = ECValues.unquoted(sources[0].text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else {
            throw syntax.fail("Say where the amount comes from.", at: sources[0])
        }
        return .stated(source: source, amount: try signed(amounts[0], in: syntax))
    }

    private func signed(_ node: Node, in syntax: ECSyntax) throws -> Decimal {
        guard let number = node.field("amount") else { throw syntax.fail("An amount is missing.", at: node) }
        let amount = try ECValues.money(number, in: syntax).value
        return node.child("minus") == nil ? amount : -amount
    }
}
