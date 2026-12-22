import Accounting
import Foundation
import GrammarParsing
import Position

/// Reads `config/settings.ec` with `ECGrammar.settings()`.
public struct ECSettingsReader: Sendable {
    typealias Node = GrammarParser.Node

    private static let parser = Result<GrammarParser, any Error> {
        try GrammarParser(language: ECGrammar.settings())
    }

    public init() {}

    public func read(
        _ source: String,
        filePath: String? = nil
    ) throws -> EntryCompilerSettings {
        let (syntax, root) = try ECSyntax.parse(Self.parser, source: source, filePath: filePath)
        var entry: EntrySettings?
        var aggregation: AggregationSettings?
        var statementData: StatementDataSettings?
        var checks = CheckSettings()

        for item in root.all("settings_item").compactMap(\.children.first) {
            switch item.name {
            case "entry_settings":
                let name = item.field("timezone")?.text ?? ""
                guard let zone = TimeZone(identifier: name) else {
                    throw syntax.fail("'\(name)' isn't a time zone such as Europe/Amsterdam.", at: item)
                }
                entry = EntrySettings(defaultTimezone: zone)
            case "aggregation":
                aggregation = try self.aggregation(item, in: syntax)
            case "checks":
                for (key, value) in zip(item.fields("key"), item.fields("value")) {
                    if key.text == "zero_amounts" {
                        guard let level = CheckSettings.Level(rawValue: text(value)) else {
                            throw syntax.fail("Expected allow, warning or error, but found '\(text(value))'.", at: value)
                        }
                        checks.zeroAmounts = level
                    } else {
                        checks.warningsAsErrors = try bool(value, in: syntax)
                    }
                }
            default:
                statementData = try self.statementData(item, in: syntax)
            }
        }

        guard let entry else {
            throw syntax.fail("The settings need entry { default_timezone = … }.", at: root)
        }
        guard let aggregation else {
            throw syntax.fail("The settings need aggregation { include_previous_periods = … }.", at: root)
        }
        return EntryCompilerSettings(entry: entry, aggregation: aggregation, statementData: statementData, checks: checks)
    }

    /// Text as written: a word, a number with its digits (`01234567` keeps its 0), or quoted text.
    private func text(_ value: Node) -> String {
        value.name == "quoted" ? ECValues.unquoted(value.text ?? "") : value.text ?? ""
    }

    private func bool(_ value: Node, in syntax: ECSyntax) throws -> Bool {
        let written = text(value).lowercased()
        let truths: Set<String> = value.name == "quoted" ? ["true", "yes", "1"] : ["true"]
        let falsehoods: Set<String> = value.name == "quoted" ? ["false", "no", "0"] : ["false"]
        if truths.contains(written) { return true }
        if falsehoods.contains(written) { return false }
        throw syntax.fail("Expected true or false, but found '\(text(value))'.", at: value)
    }

    private func integer(_ value: Node, in syntax: ECSyntax) throws -> Int {
        guard let number = Int(text(value).trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw syntax.fail("Expected a whole number, but found '\(text(value))'.", at: value)
        }
        return number
    }

    private func aggregation(_ node: Node, in syntax: ECSyntax) throws -> AggregationSettings {
        var previous: Bool?
        var find: String?
        var version: ChartVersion?

        for part in node.children {
            if part.field == "previous" {
                previous = try bool(part, in: syntax)
            } else if part.name == "chart" {
                find = part.field("find")?.text
                var major: Int?
                var minor: Int?
                for versionNode in part.all("version") {
                    for (key, value) in zip(versionNode.fields("key"), versionNode.fields("value")) {
                        if key.text == "major" { major = try integer(value, in: syntax) } else { minor = try integer(value, in: syntax) }
                    }
                    guard let major, let minor else { throw syntax.fail("Expected version { major minor }.", at: versionNode) }
                    version = ChartVersion(major: major, minor: minor)
                }
                guard find != nil else { throw syntax.fail("Expected find <keyword>.", at: part) }
                guard version != nil else { throw syntax.fail("Expected version { major minor }.", at: part) }
            }
        }

        guard let previous else { throw syntax.fail("Expected include_previous_periods.", at: node) }
        guard let find, let version else {
            throw syntax.fail("Expected chart { find <ident> version { major minor } }.", at: node)
        }
        return AggregationSettings(includePreviousPeriods: previous, chartFind: find, chartVersion: version)
    }

    private func statementData(_ node: Node, in syntax: ECSyntax) throws -> StatementDataSettings {
        var company: StatementCompanySettings?
        var equity: StatementEquitySettings?
        for part in node.children {
            if part.name == "company" { company = self.company(part) }
            if part.name == "equity" { equity = try self.equity(part, in: syntax) }
        }
        return StatementDataSettings(company: company, equity: equity)
    }

    /// `nil` leaves a field empty.
    private func optional(_ value: Node) -> String? {
        value.name == "identifier" && value.text == "nil" ? nil : text(value)
    }

    private func company(_ node: Node) -> StatementCompanySettings {
        var company = StatementCompanySettings()
        for (key, value) in zip(node.fields("key"), node.fields("value")) {
            switch key.text {
            case "name": company.name = optional(value)
            case "legal_form": company.legalForm = optional(value)
            case "kvk": company.kvk = optional(value)
            case "rsin": company.rsin = optional(value)
            case "btw": company.btw = optional(value)
            default: company.contact = optional(value)
            }
        }
        if let node = node.child("address") {
            var address = StatementCompanyAddressSettings()
            for (key, value) in zip(node.fields("key"), node.fields("value")) {
                switch key.text {
                case "street": address.street = optional(value)
                case "number": address.number = optional(value)
                case "area_code": address.areaCode = optional(value)
                default: address.city = optional(value)
                }
            }
            company.address = address
        }
        return company
    }

    private func equity(_ node: Node, in syntax: ECSyntax) throws -> StatementEquitySettings {
        var preset: String?
        var split: ProfitSplitRule?
        var views: [StatementEquityViewSettings] = []

        for (key, value) in zip(node.fields("key"), node.fields("value")) {
            if key.text == "preset" {
                preset = value.name == "number" ? ECValues.printed(text(value)) : text(value)
            } else {
                guard let rule = ProfitSplitRule(rawValue: text(value)) else {
                    throw syntax.fail("Expected \(ProfitSplitRule.allCases.map(\.rawValue).joined(separator: " or ")), but found '\(text(value))'.", at: value)
                }
                split = rule
            }
        }

        for view in node.all("view") {
            guard let alias = view.field("alias") else {
                throw syntax.fail("Expected view { use alias <preset> ... }.", at: view)
            }
            views.append(StatementEquityViewSettings(
                alias: alias.name == "number" ? ECValues.printed(text(alias)) : text(alias),
                sections: try view.all("section").map { try section($0, in: syntax) }
            ))
        }
        return StatementEquitySettings(preset: preset, views: views, profitSplit: split)
    }

    private func section(_ node: Node, in syntax: ECSyntax) throws -> StatementEquitySectionSettings {
        let standard = node.fields("standard")
        let rows = node.all("row")
        guard standard.count <= 1 else {
            throw syntax.fail("Only one standard marker per section.", at: standard[1])
        }
        guard standard.isEmpty || rows.isEmpty else {
            throw syntax.fail("A section { standard } has no rows.", at: node)
        }
        return StatementEquitySectionSettings(
            kind: standard.isEmpty ? .rows : .standard,
            rows: try rows.map { try row($0, in: syntax) }
        )
    }

    private func row(_ node: Node, in syntax: ECSyntax) throws -> StatementEquityRowSettings {
        var label: String?
        var include: Bool?
        for option in node.all("row_options").flatMap({ $0.all("row_option") }) + node.all("row_option") {
            if let free = option.child("free_text") ?? (option.children.first?.name == "free_text" ? option.children.first : nil) {
                let (keyword, body) = ECValues.freeText(free)
                guard keyword == "label" else { throw syntax.fail("Expected label or include_in_sum.", at: free) }
                label = body
            } else if let quoted = option.field("label") {
                label = text(quoted)
            } else if let value = option.field("include") {
                include = try bool(value, in: syntax)
            }
        }

        switch node.field("kind")?.text {
        case "split":
            return StatementEquityRowSettings(
                kind: .split,
                owner: StatementEntityPath(ref: try ECValues.entity(node.child("entity_ref")!, in: syntax)),
                share: try ECValues.percentage(node.field("share")!, in: syntax),
                label: label,
                includeInSum: include
            )
        case "subtotal":
            return StatementEquityRowSettings(
                kind: .subtotal,
                label: label,
                includeInSum: include,
                members: try node.all("member").map { member in
                    StatementEquityMemberSettings(
                        owner: StatementEntityPath(ref: try ECValues.entity(member.child("entity_ref")!, in: syntax)),
                        share: try ECValues.percentage(member.field("share")!, in: syntax)
                    )
                }
            )
        default:
            return StatementEquityRowSettings(
                kind: .owner,
                owner: StatementEntityPath(ref: try ECValues.entity(node.child("entity_ref")!, in: syntax))
            )
        }
    }
}
