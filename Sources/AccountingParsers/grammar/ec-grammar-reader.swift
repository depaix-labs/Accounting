import Accounting
import Foundation
import GrammarParsing
import Position
import Primitives

/// What `ECGrammar` parsed, with the place of every part, for the readers that give it meaning.
struct ECSyntax {
    typealias Node = GrammarParser.Node

    let source: String
    let filePath: String?
    private let lineStarts: [Int]
    private let utf8: [UInt8]

    init(source: String, filePath: String?) {
        self.source = source
        self.filePath = filePath
        self.utf8 = Array(source.utf8)
        var starts = [0]
        for (offset, byte) in utf8.enumerated() where byte == UInt8(ascii: "\n") {
            starts.append(offset + 1)
        }
        self.lineStarts = starts
    }

    /// Parses `source`, or throws a `ParserError` at the place it went wrong.
    static func parse(
        _ parser: Result<GrammarParser, any Error>,
        source: String,
        filePath: String?
    ) throws -> (ECSyntax, Node) {
        let syntax = ECSyntax(source: source, filePath: filePath)
        do {
            return (syntax, try parser.get().parse(source, filePath: filePath))
        } catch GrammarParser.Failure.syntax(let diagnostic) {
            throw ParserError.invalid(
                syntax.explained(diagnostic.message, at: diagnostic.utf8Range),
                at: syntax.position(diagnostic.utf8Range?.lowerBound.offset ?? 0)
            )
        } catch GrammarParser.Failure.lexical(let diagnostic) {
            throw ParserError.invalid(diagnostic.message + ".", at: syntax.position(diagnostic.range.lowerBound.offset))
        }
    }

    /// "Expected terminal 'date'" as `.ec` says it: "Expected a date such as 2025-01-31, but found '20250201'."
    func explained(
        _ message: String,
        at range: Range<Position.Offset<Position.Unit.UTF8>>?
    ) -> String {
        let names = [
            "terminal 'identifier'": "a name",
            "terminal 'number'": "a number",
            "terminal 'date'": "a date such as 2025-01-31",
            "terminal 'quoted'": "a text in quotes",
            "terminal 'free_text'": "details { … }",
        ]
        let message = message == "Unexpected trailing grammar tokens" ? "Expected the end of the file" : message
        guard message.hasPrefix("Expected ") else { return Self.counted(message) ?? message + "." }
        var said: [String] = []
        for part in message.dropFirst("Expected ".count).components(separatedBy: " or ") {
            let word = names[part] ?? (part.hasPrefix("literal ") ? String(part.dropFirst("literal ".count)) : part)
            if !said.contains(word) { said.append(word) }
        }
        let list = said.count < 2 ? said.joined() : said.dropLast().joined(separator: ", ") + " or " + said.last!
        var text = "Expected " + list
        if let range, range.upperBound.offset <= utf8.count {
            let found = String(decoding: utf8[range.lowerBound.offset..<range.upperBound.offset], as: UTF8.self)
            text += found.isEmpty ? ", but the file ends" : ", but found '\(found.prefix(40))'"
        }
        return text + "."
    }

    /// "Second date in entry" and "entry needs date" as sentences: "An entry has one date.", "An entry needs a date."
    private static func counted(_ message: String) -> String? {
        let blocks = ["line_body": "line", "check_period": "period", "vat_period": "period", "vat": "vat block", "cost": "cost"]
        func block(_ name: Substring) -> String {
            withArticle(blocks[String(name)] ?? name.replacingOccurrences(of: "_", with: " "))
        }
        func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

        if let match = message.wholeMatch(of: /Second (.+) in (\w+)/) {
            return capitalized("\(block(match.2)) has one \(match.1 == "details" ? "details block" : String(match.1)).")
        }
        if let match = message.wholeMatch(of: /(\w+) needs (.+)/) {
            let member = String(match.2)
            return capitalized("\(block(match.1)) needs \(member == "details" ? "details that say why" : withArticle(member)).")
        }
        if let match = message.wholeMatch(of: /Missing (newline.+) before '(.+)'/) {
            return "Put a \(match.1) before '\(match.2)'."
        }
        return nil
    }

    private static func withArticle(_ noun: String) -> String {
        let vowel = noun.first.map { "aeiou".contains($0) } ?? false
        return (vowel && !noun.hasPrefix("use") ? "an " : "a ") + noun
    }

    /// Line and column (in characters, from 1) of a byte offset.
    func position(_ offset: Int) -> Position {
        var low = 0
        var high = lineStarts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if lineStarts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        let start = lineStarts[low]
        let column = String(decoding: utf8[start..<min(offset, utf8.count)], as: UTF8.self).unicodeScalars.count + 1
        return Position(uncheckedFile: filePath, line: low + 1, column: column)
    }

    /// Whether a newline stands between two nodes.
    func hasNewline(from first: Node, to second: Node) -> Bool {
        let (end, start) = (first.range.upperBound.offset, second.range.lowerBound.offset)
        return end < start && utf8[end..<start].contains(UInt8(ascii: "\n"))
    }

    func position(_ node: Node) -> Position {
        position(node.range.lowerBound.offset)
    }

    func fail(_ message: String, at node: Node) -> ParserError {
        .invalid(message, at: position(node))
    }
}

extension GrammarParser.Node {
    func child(_ name: String) -> Self? {
        children.first { $0.name == name }
    }

    func all(_ name: String) -> [Self] {
        children.filter { $0.name == name }
    }

    func field(_ name: String) -> Self? {
        children.first { $0.field == name }
    }

    func fields(_ name: String) -> [Self] {
        children.filter { $0.field == name }
    }

    /// The `key = value` members, as `setting` and `required` write them: the field is the key.
    var settings: [(key: String, value: Self)] {
        children.compactMap { child in child.field.map { ($0, child) } }
    }

    /// The text of a terminal; for a production, its words joined as the old parser joined them.
    var word: String {
        text ?? children.map(\.word).joined()
    }

    var isProduction: Bool {
        text == nil
    }
}

/// Values written in `.ec`, read the way the old parser read them.
enum ECValues {
    /// `1,200.50`: commas only between groups of three, at most two decimals.
    static func money(_ node: GrammarParser.Node, in syntax: ECSyntax) throws -> Money {
        let raw = node.text ?? ""
        guard ECValues.isMoney(raw),
              let value = Decimal(string: raw.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")),
              let money = try? Money(value) else {
            throw syntax.fail("'\(raw)' isn't an amount; write 1200.00 or 1,200.00, with at most two decimals", at: node)
        }
        return money
    }

    /// A number without thousands separators.
    static func decimal(_ node: GrammarParser.Node, in syntax: ECSyntax) throws -> Decimal {
        let raw = node.text ?? ""
        guard ECValues.isNumber(raw),
              let value = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else {
            throw syntax.fail("'\(raw)' isn't a number.", at: node)
        }
        return value
    }

    static func integer(_ node: GrammarParser.Node, in syntax: ECSyntax) throws -> Int {
        let value = try decimal(node, in: syntax)
        guard let integer = Int(exactly: NSDecimalNumber(decimal: value).int64Value), Decimal(integer) == value else {
            throw syntax.fail("'\(node.text ?? "")' isn't a whole number.", at: node)
        }
        return integer
    }

    /// `1200`, `1200.5`: digits, and decimals after one point. At most 38 digits.
    static func isNumber(_ raw: String) -> Bool {
        raw.wholeMatch(of: /[0-9]+(\.[0-9]+)?/) != nil && raw.filter(\.isNumber).count <= 38
    }

    /// `1200.50`, `1,200.50`: commas only between groups of three, at most two decimals.
    static func isMoney(_ raw: String) -> Bool {
        (raw.wholeMatch(of: /[0-9]{1,3}(,[0-9]{3})+(\.[0-9]{1,2})?/) != nil
            || raw.wholeMatch(of: /[0-9]+(\.[0-9]{1,2})?/) != nil) && raw.filter(\.isNumber).count <= 38
    }

    /// A number as the old lexer printed it: `007` is `7`, `1.50` is `1.5`.
    static func printed(_ raw: String) -> String {
        guard !raw.isEmpty, raw.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == ",") }) else {
            return raw
        }
        return Decimal(string: raw.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX"))
            .map { "\($0)" } ?? raw
    }

    static func unquoted(_ raw: String) -> String {
        var out = String.UnicodeScalarView()
        var scalars = raw.unicodeScalars.dropFirst().dropLast().makeIterator()
        while let scalar = scalars.next() {
            guard scalar == "\\", let escaped = scalars.next() else {
                out.append(scalar)
                continue
            }
            switch escaped {
            case "n": out.append("\n")
            case "t": out.append("\t")
            case "r": out.append("\r")
            default: out.append(escaped)
            }
        }
        return String(out)
    }

    /// `details { text }` → `(details, " text ")`, the text exactly as written.
    static func freeText(_ node: GrammarParser.Node) -> (keyword: String, text: String) {
        let raw = node.text ?? ""
        guard let open = raw.firstIndex(of: "{"), raw.last == "}" else {
            return ("", raw)
        }
        let keyword = raw[..<open].trimmingCharacters(in: .whitespacesAndNewlines)
        return (keyword, String(raw[raw.index(after: open)..<raw.index(before: raw.endIndex)]))
    }

    private static let months = DateFormatter().with {
        $0.locale = Locale(identifier: "en_US_POSIX")
    }

    /// `2025-01-20`, `20-01-2025` or `{ year = 2025; month = january; day = 20 }`, in `timeZone`.
    static func date(
        _ node: GrammarParser.Node,
        timeZone: TimeZone,
        in syntax: ECSyntax
    ) throws -> Date {
        var year: Int?
        var month: Int?
        var day: Int?

        if let literal = node.child("date") {
            let parts = (literal.text ?? "").split(whereSeparator: { "-/.".contains($0) }).map { Int($0) }
            guard parts.count == 3, let a = parts[0], let b = parts[1], let c = parts[2] else {
                throw syntax.fail("'\(literal.text ?? "")' isn't a date.", at: literal)
            }
            let dayFirst = (literal.text ?? "").split(whereSeparator: { "-/.".contains($0) })[2].count == 4
            (year, month, day) = dayFirst ? (c, b, a) : (a, b, c)
        } else if let block = node.child("date_block") {
            for part in block.all("date_part") {
                guard let unit = part.field("unit")?.text, let value = part.field("value") else { continue }
                switch unit {
                case "year": year = try integer(value, in: syntax)
                case "day": day = try integer(value, in: syntax)
                default:
                    if value.name == "number" {
                        month = try integer(value, in: syntax)
                    } else {
                        let name = (value.text ?? "").lowercased()
                        let names = months.monthSymbols.map { $0.lowercased() }
                        let short = months.shortMonthSymbols.map { $0.lowercased() }
                        guard let index = names.firstIndex(of: name) ?? short.firstIndex(of: name) else {
                            throw syntax.fail("'\(value.text ?? "")' isn't a month.", at: value)
                        }
                        month = index + 1
                    }
                }
            }
        }

        let written = node.child("date")?.text.map { "'\($0)'" } ?? "The date block"
        guard let year, let month, let day,
              let partial = try? PartialDate(year: year, month: month, day: day),
              let date = try? partial.resolve(in: timeZone) else {
            throw syntax.fail("\(written) isn't a valid date.", at: node)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let found = calendar.dateComponents([.year, .month, .day], from: date)
        guard found.year == year, found.month == month, found.day == day else {
            throw syntax.fail("\(written) isn't a valid date.", at: node)
        }
        return date
    }

    /// `date = …` or `date infer 15`.
    static func dateSpecification(
        _ node: GrammarParser.Node,
        timeZone: TimeZone,
        in syntax: ECSyntax
    ) throws -> DateSpecification {
        if let infer = node.field("infer") {
            return .infer(day: try DayOfMonth(integer(infer, in: syntax)))
        }
        guard let value = node.child("date_value") else {
            throw syntax.fail("A date is missing.", at: node)
        }
        return .absolute(try date(value, timeZone: timeZone, in: syntax))
    }

    static func percentage(_ node: GrammarParser.Node, in syntax: ECSyntax) throws -> Percentage {
        let value = try decimal(node, in: syntax)
        guard let percentage = try? Percentage(value) else {
            throw syntax.fail("\(value) isn't a percentage from 0 to 100.", at: node)
        }
        return percentage
    }

    /// `{ Passenger car }` as the old parser joined it: words with one space, `.` and `#` attached.
    static func words(_ node: GrammarParser.Node) -> String {
        var out = ""
        for token in node.children where token.text != "{" && token.text != "}" {
            if token.text == "." || token.text == "#" {
                out.append(token.text!)
                continue
            }
            let word = token.name == "quoted" ? unquoted(token.text ?? "") : token.name == "number" ? printed(token.text ?? "") : token.text ?? ""
            if !out.isEmpty { out.append(" ") }
            out.append(word)
        }
        return out
    }

    // MARK: References

    /// One part of a path, as the old parser wrote it: `vehicle#honda_crv`, `unit(x)`.
    static func segment(_ node: GrammarParser.Node, accountCodes: Bool) -> String {
        func run(_ node: GrammarParser.Node) -> String {
            if node.name == "word_run" || node.name == "alias" {
                return node.children.map { child in
                    switch child.name {
                    case "number": accountCodes ? (child.text ?? "") : printed(child.text ?? "")
                    case "word_run": run(child)
                    default: child.text == "#" ? "#" : (child.text ?? "")
                    }
                }.joined()
            }
            return node.name == "number" ? (accountCodes ? (node.text ?? "") : printed(node.text ?? "")) : (node.text ?? "")
        }

        var name = node.field("name").map(run) ?? ""
        let variants = node.fields("variant")
        let inner = node.field("inner").map(run)
        let innerIndex = node.children.firstIndex { $0.field == "inner" }

        let before = variants.filter { variant in
            innerIndex.map { index in node.children.firstIndex { $0.range == variant.range }! < index } ?? true
        }
        let after = variants.filter { !before.map(\.range).contains($0.range) }

        for variant in before { name += "#" + run(variant) }
        guard let inner else { return name }
        if name == "unit" { return "unit(\(inner))" }
        name += "#" + inner
        for variant in after { name += "#" + run(variant) }
        return name
    }

    /// The segments of a path, with `unit(x)` folded into the one before it: `vehicle#x`.
    static func segments(_ path: GrammarParser.Node, accountCodes: Bool = false) -> [String] {
        var out: [String] = []
        for raw in path.all("segment").map({ segment($0, accountCodes: accountCodes) }) {
            if raw.hasPrefix("unit("), raw.hasSuffix(")") {
                let inner = raw.dropFirst(5).dropLast()
                if let last = out.popLast() { out.append(last + "#" + inner) } else { out.append("unit#" + inner) }
            } else {
                out.append(raw)
            }
        }
        return out
    }

    static func entity(_ node: GrammarParser.Node, in syntax: ECSyntax) throws -> EntityRef {
        if let placeholder = node.child("placeholder") {
            guard let raw = placeholder.field("kind")?.text, let kind = EntityPlaceholderKind(rawValue: raw) else {
                throw syntax.fail(
                    "Expected \(EntityPlaceholderKind.allCases.map(\.rawValue).joined(separator: "|")).",
                    at: placeholder
                )
            }
            return try EntityRef(placeholder: EntityPlaceholder(kind))
        }
        let segments = node.child("path").map { self.segments($0) } ?? []
        switch segments.count {
        case 1: return .init(class: nil, family: nil, alias: try EntityAlias.parse(segments[0]))
        case 2: return .init(class: segments[0], family: nil, alias: try EntityAlias.parse(segments[1]))
        case 3: return .init(class: segments[0], family: segments[1], alias: try EntityAlias.parse(segments[2]))
        default: throw syntax.fail("An entity path has one to three parts.", at: node)
        }
    }

    /// `WOmzNodOdh`, `10201` or `assets.bank.main`. Codes keep their digits as written inside
    /// parentheses, and are read as a number outside them, as before.
    static func account(_ node: GrammarParser.Node, inParentheses: Bool, in syntax: ECSyntax) throws -> AccountRef {
        guard let path = node.child("path") else {
            throw syntax.fail("An account is missing.", at: node)
        }
        let segments = self.segments(path, accountCodes: inParentheses)
        if let first = segments.first, let number = Int(first) {
            return .code(inParentheses ? first : String(number))
        }
        return segments.count == 1 ? .identifier(segments[0]) : .path(segments)
    }
}

private extension DateFormatter {
    func with(_ change: (DateFormatter) -> Void) -> DateFormatter {
        change(self)
        return self
    }
}
