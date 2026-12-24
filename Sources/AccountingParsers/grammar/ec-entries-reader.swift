import Accounting
import Foundation
import GrammarParsing
import Position
import Primitives

/// Reads `entries/**.ec` with `ECGrammar.entries()`. The replacement of
/// `EntryCompilerEntriesParser`; both run side by side until they agree on the books.
public struct ECEntriesReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.entries())
    }

    public let timeZone: TimeZone

    public init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> [Entry] {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        return try root.all("entry").map { try entry($0, in: syntax) }
    }

    private func entry(_ node: Node, in syntax: ECSyntax) throws -> Entry {
        // Its members, between `entry {` and `}`. The grammar has counted them.
        let items = node.children.dropFirst(2).dropLast()
        let location = items.first.map(syntax.position) ?? syntax.position(node.children.last!)
        var id: Int?
        var date: DateSpecification?
        var history: EntryHistory?
        var sort: EntrySort?
        var lines: [Line] = []
        var details: String?
        var timezone: String?
        var references: [Int] = []
        var vat: VATAnnotation?
        var metadata: [String: String] = [:]
        var mistake: Mistake?
        var select: EntrySelect?
        var zone = timeZone

        for item in items {
            switch item.name {
            case "id_field":
                id = try ECValues.integer(item.field("value")!, in: syntax)

            case "timezone_field":
                let name = item.field("value")?.text ?? ""
                guard let parsed = TimeZone(identifier: name) else {
                    throw syntax.fail("'\(name)' isn't a time zone such as Europe/Amsterdam.", at: item)
                }
                zone = parsed
                timezone = parsed.identifier

            case "date_field":
                date = try ECValues.dateSpecification(item, timeZone: zone, in: syntax)

            case "history":
                history = try self.history(item, timeZone: zone, in: syntax)

            case "sort_field":
                let raw = item.field("value")?.text ?? ""
                guard let parsed = try? EntrySort.parse(from: raw) else {
                    throw syntax.fail("Expected regular|adjusting, but found '\(raw)'.", at: item)
                }
                sort = parsed

            case "free_text":
                let (keyword, text) = ECValues.freeText(item)
                guard keyword == "details" else {
                    throw syntax.fail("Expected id|timezone|date|history|sort|details|for|in|posting|line|transactions|vat|metadata|mistake|select, but found '\(keyword)'.", at: item)
                }
                details = text

            case "for_line":
                lines += try self.lines(
                    entities: item.child("entity_targets")!,
                    accounts: item.child("account_targets")!,
                    body: item.child("line_body")!,
                    at: syntax.position(item),
                    in: syntax
                )

            case "in_line":
                let accounts = item.child("account_targets")!
                let members = item.all("in_member")
                let grouped = item.children.contains { $0.text == "{" }
                for member in members {
                    lines += try self.lines(
                        entities: member.child("entity_targets")!,
                        accounts: accounts,
                        body: member.child("line_body")!,
                        at: syntax.position(grouped ? member : item),
                        in: syntax
                    )
                }

            case "posting":
                lines += try posting(item, in: syntax)

            case "transactions":
                references += try item.fields("id").map { try ECValues.integer($0, in: syntax) }

            case "vat":
                vat = try self.vat(item, in: syntax)

            case "metadata":
                for (key, value) in try ECMetadata.read(item, in: syntax) {
                    metadata[key] = value
                }

            case "mistake":
                mistake = try self.mistake(item, in: syntax)

            case "select":
                select = EntrySelect(
                    groups: EntrySelect.normalizedUniqueGroups(
                        item.fields("group").map { group in
                            switch group.name {
                            case "quoted": ECValues.unquoted(group.text ?? "")
                            case "number": ECValues.printed(group.text ?? "")
                            default: group.text ?? ""
                            }
                        }
                    )
                )

            default:
                throw syntax.fail("Unexpected '\(item.name)'.", at: item)
            }
        }

        guard let id, let date else {
            throw ParserError.invalid("An entry needs an id and a date.", at: location)
        }
        guard !lines.isEmpty || details != nil || mistake != nil else {
            throw ParserError.invalid("An entry needs a line, or details that say why there is none.", at: location)
        }

        var seen = Set<Int>()
        return Entry(
            id: id,
            date: date,
            history: history,
            sort: sort,
            lines: lines,
            details: details,
            timezone: timezone,
            transactionReferences: references.filter { seen.insert($0).inserted },
            vat: vat,
            metadata: metadata,
            location: location,
            mistake: mistake,
            select: select
        )
    }

    private func lines(
        entities: Node,
        accounts: Node,
        body: Node,
        at location: Position,
        in syntax: ECSyntax
    ) throws -> [Line] {
        let entityRefs = try entities.all("entity_ref").map { try ECValues.entity($0, in: syntax) }
        let inParentheses = accounts.children.first?.text == "("
        let accountRefs = try accounts.all("account_ref").map {
            try ECValues.account($0, inParentheses: inParentheses, in: syntax)
        }
        var adjustment: InventoryAdjustment?

        for item in body.children where item.isProduction {
            switch item.name {
            case "amount":
                continue
            case "inventory_change":
                guard adjustment == nil else { throw syntax.fail("A line has one inventory adjustment.", at: item) }
                adjustment = try change(item, in: syntax)
            default:
                guard adjustment == nil else { throw syntax.fail("A line has one inventory adjustment.", at: item) }
                adjustment = try inventory(item, in: syntax)
            }
        }

        let amounts = try self.amounts(body, at: location, in: syntax)
        return entityRefs.flatMap { entity in
            accountRefs.flatMap { account in
                Self.lines(amounts, on: entity, in: account, adjustment: adjustment)
            }
        }
    }

    private typealias Amount = (direction: Direction, amount: Money, location: Position)

    /// One line per amount, so that nothing is netted: the reports add them up. What is in stock
    /// changes once, with the first.
    private static func lines(
        _ amounts: [Amount],
        on entity: EntityRef,
        in account: AccountRef,
        adjustment: InventoryAdjustment?
    ) -> [Line] {
        amounts.enumerated().map { index, amount in
            Line(entity: entity, account: account, direction: amount.direction, amount: amount.amount,
                 adjustment: index == 0 ? adjustment : nil, location: amount.location)
        }
    }

    /// The amounts of a block in the order written. A single one is at `location`, the place of the
    /// whole line; of several, each is at its own.
    private func amounts(_ block: Node, at location: Position, in syntax: ECSyntax) throws -> [Amount] {
        let written = block.all("amount")
        return try written.map { node in
            let (direction, amount) = try self.amount(node, in: syntax)
            return (direction, amount, written.count == 1 ? location : syntax.position(node))
        }
    }

    private func amount(_ node: Node, in syntax: ECSyntax) throws -> (Direction, Money) {
        let written = node.field("direction")?.text ?? ""
        return (["debit", "dr"].contains(written) ? .debit : .credit, try ECValues.money(node.field("value")!, in: syntax))
    }

    private static let additions: Set<String> = ["adding", "addition", "add"]
    private static let reductions: Set<String> = ["removing", "reduction", "remove", "rm"]

    private func change(_ node: Node, in syntax: ECSyntax) throws -> InventoryAdjustment {
        let count = NSDecimalNumber(decimal: try ECValues.decimal(node.field("count")!, in: syntax)).doubleValue
        let adds = Self.additions.contains(node.field("mutation")?.text ?? "")
        return InventoryAdjustment(mutation: adds ? .addition : .reduction, count: count)
    }

    private func inventory(_ node: Node, in syntax: ECSyntax) throws -> InventoryAdjustment {
        var net = 0.0
        var mutation: InventoryAdjustmentDirection?
        var count: Double?

        for part in node.children {
            if part.name == "inventory_change" {
                let change = try change(part, in: syntax)
                net += change.mutation == .addition ? change.count : -change.count
            } else if part.field == "mutation" {
                let written = part.text ?? ""
                guard Self.additions.contains(written) || Self.reductions.contains(written) else {
                    throw syntax.fail("Expected add/remove, but found '\(written)'.", at: part)
                }
                mutation = Self.additions.contains(written) ? .addition : .reduction
            } else if part.field == "count" {
                count = NSDecimalNumber(decimal: try ECValues.decimal(part, in: syntax)).doubleValue
            }
            if let pending = mutation, let amount = count {
                net += pending == .addition ? amount : -amount
                mutation = nil
                count = nil
            }
        }

        guard (mutation == nil) == (count == nil) else {
            throw syntax.fail("An inventory change needs both mutation and count.", at: node)
        }
        return InventoryAdjustment(mutation: net >= 0 ? .addition : .reduction, count: abs(net))
    }

    private func posting(_ node: Node, in syntax: ECSyntax) throws -> [Line] {
        var entity: EntityRef?
        var account: AccountRef?
        var adjustment: InventoryAdjustment?

        for part in node.children where part.isProduction {
            switch part.name {
            case "entity_ref": entity = try ECValues.entity(part, in: syntax)
            case "account_ref": account = try ECValues.account(part, inParentheses: false, in: syntax)
            case "amount": continue
            default: adjustment = try inventory(part, in: syntax)
            }
        }

        guard let entity, let account else {
            throw syntax.fail("A posting needs an entity and an account.", at: node)
        }
        return Self.lines(
            try amounts(node, at: syntax.position(node), in: syntax),
            on: entity, in: account, adjustment: adjustment
        )
    }

    private func history(_ node: Node, timeZone: TimeZone, in syntax: ECSyntax) throws -> EntryHistory {
        EntryHistory(events: try node.all("history_event").map { event in
            let raw = event.field("kind")?.text ?? ""
            guard let kind = try? EntryHistoryEventKind.parse(from: raw) else {
                throw syntax.fail("Expected recorded|corrected|adjusted.", at: event)
            }
            var date: DateSpecification?
            var details: String?
            for part in event.children where part.name == "date_field" || part.name == "free_text" {
                if part.name == "date_field" {
                    date = try ECValues.dateSpecification(part, timeZone: timeZone, in: syntax)
                } else {
                    details = ECValues.freeText(part).text
                }
            }
            guard let date else { throw syntax.fail("A history event needs a date.", at: event) }
            return EntryHistoryEvent(kind: kind, date: date, details: details, location: syntax.position(event))
        })
    }

    private func vat(_ node: Node, in syntax: ECSyntax) throws -> VATAnnotation {
        var kind: VATKind?
        var period: VATPeriod?

        for part in node.children {
            if part.field == "kind" {
                let raw = (part.name == "quoted" ? ECValues.unquoted(part.text ?? "") : part.text ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard let parsed = ["settlement": VATKind.settlement, "filing": .filing, "correction": .correction][raw] else {
                    throw syntax.fail("Expected settlement|filing|correction.", at: part)
                }
                kind = parsed
            } else if part.name == "vat_period" {
                var year: Int?
                var quarter: VATQuarter?
                for (unit, value) in part.settings {
                    let number: Int
                    if value.name == "number" {
                        number = try ECValues.integer(value, in: syntax)
                    } else {
                        let text = value.name == "quoted" ? ECValues.unquoted(value.text ?? "") : value.text ?? ""
                        guard let parsed = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                            throw syntax.fail("Expected a whole number.", at: value)
                        }
                        number = parsed
                    }
                    if unit == "year" {
                        year = number
                    } else {
                        guard let parsed = [1: VATQuarter.q1, 2: .q2, 3: .q3, 4: .q4][number] else {
                            throw syntax.fail("Expected 1|2|3|4.", at: value)
                        }
                        quarter = parsed
                    }
                }
                guard let year, let quarter else { throw syntax.fail("A period needs a year and a quarter.", at: part) }
                period = VATPeriod(year: year, quarter: quarter)
            }
        }

        guard let period else { throw syntax.fail("A vat block needs a period.", at: node) }
        return VATAnnotation(kind: kind ?? .settlement, period: period)
    }

    private func mistake(_ node: Node, in syntax: ECSyntax) throws -> Mistake {
        var details: String?
        var payable: Decimal?
        var receivable: Decimal?

        for part in node.children {
            if part.name == "free_text" {
                let (keyword, text) = ECValues.freeText(part)
                guard keyword == "details" else { throw syntax.fail("Expected details|resolvable|}.", at: part) }
                details = text
            } else if part.name == "resolvable" {
                for (side, value) in part.settings {
                    let amount = try ECValues.decimal(value, in: syntax)
                    if side == "payable" { payable = amount } else { receivable = amount }
                }
            }
        }

        let resolvable = payable == nil && receivable == nil ? nil : Resolvable(payable: payable, receivable: receivable)
        return Mistake(details: details, resolvable: resolvable)
    }
}

/// `metadata { key = value … }`, split into pairs the way the old parser did: an unquoted value runs
/// up to a comma, `;`, the end, or the next `key =`; its words are joined with spaces. Between two
/// pairs stands one of those marks or a newline.
enum ECMetadata {
    typealias Node = GrammarParser.Node

    static func read(_ node: Node, in syntax: ECSyntax) throws -> [String: String] {
        let tokens = node.all("meta_token").compactMap(\.children.first)
        var out: [String: String] = [:]
        var index = 0

        func isWord(_ token: Node) -> Bool { token.name == "identifier" && token.field == nil }
        func isSeparator(_ token: Node) -> Bool { token.text == "," || token.text == ";" }
        func isKeyStart(_ at: Int) -> Bool {
            at + 1 < tokens.count && isWord(tokens[at]) && tokens[at + 1].text == "="
        }
        func text(of token: Node) -> String? {
            switch token.name {
            case "quoted": ECValues.unquoted(token.text ?? "")
            case "number": ECValues.printed(token.text ?? "")
            case "identifier", "date": token.text
            default: nil
            }
        }
        func append(_ token: Node, to out: inout String) -> Bool {
            if token.text == "." { out.append("."); return true }
            if token.text == "#" { out.append("#"); return true }
            guard let word = text(of: token) else { return false }
            if !out.isEmpty { out.append(" ") }
            out.append(word)
            return true
        }

        while index < tokens.count {
            let token = tokens[index]
            if token.text == "=" || isSeparator(token) {
                index += 1
                continue
            }
            guard isWord(token) else {
                throw syntax.fail("Expected a key, but found '\(token.word)'.", at: token)
            }
            let key = token.text ?? ""
            if index > 0, !isSeparator(tokens[index - 1]), !syntax.hasNewline(from: tokens[index - 1], to: token) {
                throw syntax.fail("Put a newline, ';' or ',' before '\(key)'.", at: token)
            }
            index += 1
            guard index < tokens.count, tokens[index].text == "=" else {
                throw syntax.fail("Expected '=' after \(key).", at: token)
            }
            index += 1

            var value = ""
            if index < tokens.count, tokens[index].name == "quoted" {
                value = ECValues.unquoted(tokens[index].text ?? "")
                index += 1
            } else if index < tokens.count, tokens[index].name == "meta_block" {
                for inner in tokens[index].all("meta_token").compactMap(\.children.first) {
                    guard append(inner, to: &value) else {
                        throw syntax.fail("Expected verbatim block content.", at: inner)
                    }
                }
                index += 1
            } else {
                while index < tokens.count, !isSeparator(tokens[index]), !isKeyStart(index),
                      append(tokens[index], to: &value) {
                    index += 1
                }
            }
            out[key] = value
        }
        return out
    }
}
