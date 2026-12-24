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
        let checks = try node.all("issue_item").compactMap { $0.child("check") }.map { block in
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
        func one(_ nodes: [Node], _ name: String) throws -> Node {
            guard let first = nodes.first else { throw syntax.fail("A check needs \(name).", at: node) }
            guard nodes.count == 1 else { throw syntax.fail("A check has \(name) once.", at: nodes[1]) }
            return first
        }

        let name = try one(node.fields("figure"), "a figure")
        guard let figure = Figure(rawValue: name.text ?? "") else {
            throw syntax.fail("There is no figure '\(name.text ?? "")'; `ec figures` lists them.", at: name)
        }

        let block = try one(node.all("check_period"), "a period")
        var parts: [String: Int] = [:]
        for part in block.all("period_part") {
            guard let unit = part.field("unit")?.text, let value = part.field("value") else { continue }
            guard parts.updateValue(try ECValues.integer(value, in: syntax), forKey: unit) == nil else {
                throw syntax.fail("A period has one \(unit).", at: part)
            }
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

        let against = try self.against(try one(node.all("against"), "against"), figure: figure, in: syntax)

        let written = try one(node.all("signed_amount"), "a difference")
        let difference = try signed(written, in: syntax)
        guard difference != 0 else {
            throw syntax.fail("A difference of 0 isn't a discrepancy.", at: written)
        }

        return FigureCheck(figure: figure, period: period, against: against, difference: difference)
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
