import Accounting
import Foundation
import GrammarParsing
import Position
import Primitives

/// Reads `documents/**.ec` with `ECGrammar.documents()`. A date is a day in the zone of the books.
public struct ECDocumentsReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.documents())
    }

    public let timeZone: TimeZone

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> [ECDocument] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        return try root.all("document").map { try document($0, in: syntax) }
    }

    private func scalar(_ node: Node) -> String {
        switch node.name {
        case "quoted": ECValues.unquoted(node.text ?? "")
        case "number": ECValues.printed(node.text ?? "")
        default: node.text ?? ""
        }
    }

    private func pairs(_ node: Node) -> [(String, Node)] {
        zip(node.fields("key").map { $0.text ?? "" }, node.fields("value")).map { ($0, $1) }
    }

    private func bool(_ node: Node, in syntax: ECSyntax) throws -> Bool {
        let written = scalar(node).lowercased()
        let truths: Set<String> = node.name == "quoted" ? ["true", "yes", "1"] : ["true"]
        let falsehoods: Set<String> = node.name == "quoted" ? ["false", "no", "0"] : ["false"]
        if truths.contains(written) { return true }
        if falsehoods.contains(written) { return false }
        throw syntax.fail("Expected true or false, but found '\(scalar(node))'.", at: node)
    }

    private func document(_ node: Node, in syntax: ECSyntax) throws -> ECDocument {
        var values: [String: String] = [:]
        var date: Date?
        var lists: [String: [String]] = [:]
        var metaRows: [ECDocumentMetaRow] = []
        var blocks: [ECDocumentBlock] = []
        var assets: ECDocumentAssets?

        for item in node.all("document_item") {
            if let key = item.field("key")?.text, let value = item.field("value") {
                if key == "date" {
                    let written = scalar(value)
                    let parts = written.split(separator: "-").map { Int($0) }
                    guard value.name == "date" || value.name == "quoted", parts.count == 3,
                          let year = parts[0], let month = parts[1], let day = parts[2],
                          let partial = try? PartialDate(year: year, month: month, day: day),
                          let resolved = try? partial.resolve(in: timeZone) else {
                        throw syntax.fail("Expected a date such as 2025-01-31, but found '\(written)'.", at: value)
                    }
                    date = resolved
                } else {
                    values[key == "plaats" ? "place" : key] = scalar(value)
                }
                continue
            }
            if let list = item.field("list")?.text {
                lists[list] = item.fields("item").map(scalar)
                continue
            }
            guard let block = item.children.first else { continue }
            switch block.name {
            case "assets":
                let fields = Dictionary(pairs(block).map { ($0.0, scalar($0.1)) }, uniquingKeysWith: { $1 })
                assets = ECDocumentAssets(signatureImagePath: fields["signature_image_path"] ?? fields["signature_symbol"])
            case "meta_row":
                let fields = Dictionary(pairs(block).map { ($0.0, scalar($0.1)) }, uniquingKeysWith: { $1 })
                guard let label = fields["label"] else { throw syntax.fail("Expected meta_row label.", at: block) }
                guard let value = fields["value"] else { throw syntax.fail("Expected meta_row value.", at: block) }
                metaRows.append(ECDocumentMetaRow(label: label, value: value))
            case "section":
                let fields = pairs(block)
                blocks.append(.section(ECDocumentSection(
                    header: fields.last { $0.0 == "header" }.map { scalar($0.1) },
                    paragraphs: fields.filter { $0.0 == "paragraph" }.map { scalar($0.1) },
                    template: fields.last { $0.0 == "template" }.map { scalar($0.1) }
                )))
            case "discrepancy":
                let fields = pairs(block)
                guard let heading = fields.last(where: { $0.0 == "heading" }).map({ scalar($0.1) }) else {
                    throw syntax.fail("Expected discrepancy heading.", at: block)
                }
                blocks.append(.discrepancy(ECDocumentDiscrepancyBlock(
                    heading: heading,
                    label: fields.last { $0.0 == "label" }.map { scalar($0.1) },
                    paragraphs: fields.filter { $0.0 == "paragraph" }.map { scalar($0.1) }
                )))
            case "attachments":
                let fields = pairs(block)
                var groups = block.all("group").map { group in
                    ECDocumentAttachmentGroup(items: group.fields("value").map(scalar))
                }
                let loose = fields.filter { $0.0 == "item" }.map { scalar($0.1) }
                if !loose.isEmpty { groups.insert(ECDocumentAttachmentGroup(items: loose), at: 0) }
                blocks.append(.attachments(ECDocumentAttachmentsBlock(
                    title: fields.last { $0.0 == "title" }.map { scalar($0.1) },
                    groups: groups
                )))
            case "signature":
                var image = true
                var withDate = true
                for (key, value) in pairs(block) {
                    if key == "include_image" { image = try bool(value, in: syntax) } else { withDate = try bool(value, in: syntax) }
                }
                blocks.append(.signature(ECDocumentSignatureBlock(includeSignatureImage: image, includeDate: withDate)))
            default:
                continue
            }
        }

        guard let id = values["id"] else { throw syntax.fail("Expected document id.", at: node) }
        guard let rawKind = values["kind"] else { throw syntax.fail("Expected document kind.", at: node) }
        guard let kind = ECDocumentKind(rawValue: rawKind) else {
            throw syntax.fail("'\(rawKind)' isn't a known document kind.", at: node)
        }

        return ECDocument(
            id: id,
            kind: kind,
            title: values["title"],
            subtitle: values["subtitle"],
            recipient: values["recipient"],
            subjectPrefix: values["subject_prefix"],
            senderName: values["sender_name"],
            senderRole: values["sender_role"],
            place: values["place"],
            date: date,
            periods: lists["periods"] ?? [],
            footerLines: lists["footer_lines"] ?? [],
            administratorLines: lists["administrator_lines"] ?? [],
            footerNote: values["footer_note"],
            metaRows: metaRows,
            blocks: blocks,
            assets: assets
        )
    }
}
