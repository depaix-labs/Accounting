import Accounting
import Foundation
import GrammarParsing
import Position

/// Reads `config/accounts/**.ec`, accounts declared by hand. Not loaded yet: RGS is the chart.
public struct ECAccountsReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.accounts())
    }

    public init() {}

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> [AccountDef] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        return try root.all("account").map { try account($0, in: syntax) }
    }

    private func text(_ node: Node) -> String {
        switch node.name {
        case "quoted": ECValues.unquoted(node.text ?? "")
        case "number": ECValues.printed(node.text ?? "")
        default: node.text ?? ""
        }
    }

    private func account(_ node: Node, in syntax: ECSyntax) throws -> AccountDef {
        var code: String?
        var label: String?
        var direction: Direction?
        var level: Int?
        var identifiers: RGSIdentifiers?
        var applicability: Applicability?

        for part in node.children {
            switch part.field ?? part.name {
            case "code":
                code = String(try ECValues.integer(part, in: syntax))
            case "label":
                label = text(part)
            case "free_text":
                let (keyword, body) = ECValues.freeText(part)
                guard keyword == "label" else {
                    throw syntax.fail("Expected use/label/direction/level/identifiers/applicability, but found '\(keyword)'.", at: part)
                }
                label = body
            case "direction":
                guard let parsed = try? Direction(raw: part.text ?? "") else {
                    throw syntax.fail("Expected debit|credit|dr|cr, but found '\(part.text ?? "")'.", at: part)
                }
                direction = parsed
            case "level":
                level = try ECValues.integer(part, in: syntax)
            case "identifiers":
                let fields = Dictionary(zip(part.fields("key").map { $0.text ?? "" }, part.fields("value").map(text)), uniquingKeysWith: { $1 })
                identifiers = RGSIdentifiers(rgs: fields["rgs"] ?? "", omslag: fields["omslag"])
            case "applicability":
                let fields = Dictionary(zip(part.fields("key").map { $0.text ?? "" }, part.fields("value").map(text)), uniquingKeysWith: { $1 })
                applicability = Applicability(
                    zzp: fields["zzp"] ?? "", ez: fields["ez"] ?? "", bv: fields["bv"] ?? "",
                    svc: fields["svc"] ?? "", branche: fields["branche"] ?? ""
                )
            default:
                continue
            }
        }

        guard let code else { throw syntax.fail("An account needs use code <number>.", at: node) }
        return AccountDef(
            code: code, label: label, direction: direction, level: level,
            identifiers: identifiers, applicability: applicability
        )
    }
}
