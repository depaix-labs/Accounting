import enum Grammar.Grammar
import GrammarPrimitives

/// The `.ec` language as a `Grammar.Language`, read by `GrammarParser`. Meaning is given by the
/// readers in this folder: the grammar only says what can be written where.
public enum ECGrammar {
    /// Words that start a free-text block: `details { anything, also {braces} }`.
    static let freeTextKeywords = ["details", "label", "reason", "display"]

    static let freeText = Grammar.Terminal(
        "free_text",
        .balanced(prefix: "(\(freeTextKeywords.joined(separator: "|")))", open: "{", close: "}"),
        priority: 2,
        role: "string"
    )
    static let date = Grammar.Terminal(
        "date",
        .regex("[0-9]{4}[-/.][0-9]{2}[-/.][0-9]{2}|[0-9]{2}[-/.][0-9]{2}[-/.][0-9]{4}"),
        priority: 1,
        role: "number"
    )
    /// Everything a number could be; the readers decide whether it is one (`1.2.3` isn't).
    static let number = Grammar.Terminal("number", .regex("[0-9][0-9.]*(,[0-9][0-9.]*)*"), role: "number")
    static let quoted = Grammar.Terminal.quoted
    static let identifier = Grammar.Terminal.identifier(allowing: "/-")
    static let lineComment = Grammar.Terminal.lineComment()

    /// Punctuation that `.ec` has but a file kind may not use. As a token no rule takes, it is reported
    /// as "Expected …, but found '('" rather than as text that isn't `.ec` at all.
    static let punctuation = Grammar.Terminal("punctuation", .regex("->|[(),]"))

    /// In the order the lexer tries them.
    static let terminals = [freeText, date, number, quoted, identifier, lineComment]

    /// The words the old lexer made keywords in entity files; an alias run stops at them.
    static let entityKeywords: [String] = [
        "id", "details", "date", "infer", "timezone", "true", "false", "reference", "placeholder",
        "use", "code", "alias", "rollforward", "identifiers", "metadata", "amount", "currency",
        "year", "month", "day", "domain", "content", "variant", "subvariant", "trait", "collapses",
        "ownership", "change", "effective_date", "percentage",
        "asset", "depreciation", "valuation", "acquisition_cost", "direct", "indirect", "commission_date",
        "method", "useful_life", "residual_value", "linked_entry", "capex", "acquisition", "acquisition_date",
        "aggregation", "chart", "find", "version", "major", "minor", "entity", "label", "reason", "display",
    ]

    static let nonKeyword = "(?!(?:\(entityKeywords.joined(separator: "|")))$)[\\p{L}_][\\p{L}\\p{N}_/-]*"

    /// Any whitespace, also a non-breaking space pasted in from elsewhere.
    static let extras: [any Grammar.Composable] = [Grammar.pattern("\\s+"), lineComment]

    static func language(
        _ name: String,
        _ file: some Grammar.Definition,
        terminals: [Grammar.Terminal] = terminals
    ) throws -> Grammar.Language {
        try Grammar.Language(name: name, start: file, terminals: terminals, extras: extras, word: identifier)
    }

    /// `keyword { … }` with a newline or `;` between its members, as everywhere in `.ec`.
    static func block(
        _ name: String,
        keyword: String? = nil,
        @Grammar.Builder _ members: @escaping @Sendable () -> [Grammar.Fragment],
        @Grammar.Builder header: @escaping @Sendable () -> [Grammar.Fragment] = { [] }
    ) -> Block {
        Block(name, keyword: keyword, order: .statements(), members, header: header)
    }

    /// `key = value` for any of these keys, each at most once. The value is in the field `key`.
    static func setting(_ keys: String..., to value: some Grammar.Composable) -> Either {
        Either { for key in keys { Grammar.assignment(key, value.field(key)).atMostOnce() } }
    }

    /// `key = value` for each of these keys, exactly once.
    static func required(_ keys: String..., to value: some Grammar.Composable) -> Either {
        Either { for key in keys { Grammar.assignment(key, value.field(key)).once() } }
    }

    /// Only the words of `.ec`, for an editor: any order, also half written. Documents have no
    /// free-text blocks.
    public static func lexical(freeText withFreeText: Bool) throws -> Grammar.Language {
        let words = Rule("source_file") {
            Either {
                if withFreeText { freeText }
                date; number; quoted; identifier
                "{"; "}"; "("; ")"; "->"; "."; "="; ","; ";"; "#"
            }.many()
        }
        return try language(
            withFreeText ? "ec_words" : "ec_words_plain",
            words,
            terminals: withFreeText ? terminals : terminals.filter { $0 != freeText }
        )
    }
}
