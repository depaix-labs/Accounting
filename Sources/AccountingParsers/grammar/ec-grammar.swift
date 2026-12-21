import enum Grammar.Grammar

/// The `.ec` language as a `Grammar.Language`, read by `GrammarParser`. Meaning is given by the
/// readers in this folder: the grammar only says what can be written where.
public enum ECGrammar {
    typealias E = Grammar.Expression

    static func t(_ name: String) -> E { .symbol(.terminal(name)) }
    static func p(_ name: String) -> E { .symbol(.production(name)) }
    static func l(_ text: String) -> E { .literal(text) }
    static func seq(_ items: E...) -> E { .sequence(items) }
    static func any(_ items: E...) -> E { .choice(items) }
    static func many(_ item: E) -> E { .repeat0(item) }
    static func some(_ item: E) -> E { .repeat1(item) }
    static func opt(_ item: E) -> E { .optional(item) }
    static func block(_ keyword: String, _ items: E...) -> E {
        seq(l(keyword), l("{"), many(items.count == 1 ? items[0] : .choice(items)), l("}"))
    }

    /// Words that start a free-text block: `details { anything, also {braces} }`.
    static let freeTextKeywords = ["details", "label", "reason", "display"]

    static let terminals: [Grammar.Terminal] = [
        .init(
            name: "free_text",
            pattern: .balanced(prefix: "(\(freeTextKeywords.joined(separator: "|")))", open: "{", close: "}"),
            lexicalPriority: 2,
            role: "string"
        ),
        .init(
            name: "date",
            pattern: .regex("[0-9]{4}[-/.][0-9]{2}[-/.][0-9]{2}|[0-9]{2}[-/.][0-9]{2}[-/.][0-9]{4}"),
            lexicalPriority: 1,
            role: "number"
        ),
        .init(name: "number", pattern: .regex("[0-9]{1,3}(,[0-9]{3})+(\\.[0-9]+)?|[0-9]+(\\.[0-9]+)?"), role: "number"),
        .init(name: "quoted", pattern: .regex(#""([^"\\]|\\.)*""#), role: "string"),
        .init(name: "identifier", pattern: .regex("[\\p{L}_][\\p{L}\\p{N}_/-]*")),
        .init(name: "line_comment", pattern: .regex("//[^\\n]*"), role: "comment"),
    ]

    /// Any whitespace, also a non-breaking space pasted in from elsewhere.
    static let extras: [E] = [.pattern("\\s+"), t("line_comment")]

    /// References, dates and the other pieces several files share.
    static let shared: [Grammar.Production] = [
        // `objects.usable.vehicle#honda_crv`, `vehicle(honda_crv)`, `15_pro_max#rev2`
        .init(name: "path", expression: seq(p("segment"), many(seq(any(l("."), l("->")), p("segment"))))),
        .init(name: "segment", expression: seq(
            .field("name", any(t("identifier"), p("word_run"))),
            many(seq(l("#"), .field("variant", p("word_run")))),
            opt(seq(l("("), .field("inner", p("alias")), l(")"), many(seq(l("#"), .field("variant", p("word_run"))))))
        )),
        .init(name: "word_run", expression: some(any(t("identifier"), t("number")))),
        .init(name: "alias", expression: seq(p("word_run"), many(seq(l("#"), p("word_run"))))),
        .init(name: "entity_ref", expression: any(p("placeholder"), p("path"))),
        .init(name: "placeholder", expression: seq(l("placeholder"), l("("), .field("kind", t("identifier")), l(")"))),
        .init(name: "account_ref", expression: any(
            seq(l("account"), l("("), p("path"), l(")")),
            seq(l("account"), p("path")),
            p("path")
        )),
        .init(name: "date_value", expression: any(t("date"), p("date_block"))),
        .init(name: "date_block", expression: seq(l("{"), many(p("date_part")), l("}"))),
        .init(name: "date_part", expression: seq(
            .field("unit", any(l("year"), l("month"), l("day"))), l("="),
            .field("value", any(t("number"), t("identifier")))
        )),
        // Split into `key = value` pairs by the reader, the way the old parser did.
        .init(name: "metadata", expression: block("metadata", p("meta_token"))),
        .init(name: "meta_token", expression: any(
            t("free_text"), t("quoted"), t("date"), t("number"), t("identifier"),
            l("."), l("#"), l("="), l(","), p("meta_block")
        )),
        .init(name: "meta_block", expression: seq(l("{"), many(p("meta_token")), l("}"))),
    ]

    /// `entries/**.ec`: a list of `entry { … }`.
    public static func entries() throws -> Grammar.Language {
        try Grammar.Language(
            name: "ec_entries",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(p("entry"))),
                .init(name: "entry", expression: block("entry", p("entry_item"))),
                .init(name: "entry_item", expression: any(
                    p("id_field"), p("timezone_field"), p("date_field"), p("history"), p("sort_field"),
                    t("free_text"), p("for_line"), p("in_line"), p("posting"), p("transactions"),
                    p("vat"), p("metadata"), p("mistake"), p("select")
                )),
                .init(name: "id_field", expression: seq(l("id"), l("="), .field("value", t("number")))),
                .init(name: "timezone_field", expression: seq(l("timezone"), l("{"), .field("value", t("identifier")), l("}"))),
                // An entry's date has `=` or `infer`; without either it is refused, as before.
                .init(name: "date_field", expression: seq(l("date"), any(
                    seq(l("="), p("date_value")),
                    seq(l("infer"), .field("infer", t("number")))
                ))),
                .init(name: "sort_field", expression: seq(l("sort"), .field("value", t("identifier")))),
                .init(name: "history", expression: block("history", p("history_event"))),
                .init(name: "history_event", expression: seq(
                    .field("kind", any(l("recorded"), l("corrected"), l("adjusted"))),
                    l("{"), many(any(p("date_field"), t("free_text"))), l("}")
                )),
                .init(name: "for_line", expression: seq(
                    l("for"), p("entity_targets"), l("in"), p("account_targets"), p("line_body")
                )),
                .init(name: "in_line", expression: seq(
                    l("in"), p("account_targets"),
                    any(seq(l("{"), many(p("in_member")), l("}")), p("in_member"))
                )),
                .init(name: "in_member", expression: seq(l("for"), p("entity_targets"), p("line_body"))),
                .init(name: "entity_targets", expression: any(
                    seq(l("("), p("entity_ref"), many(seq(l(","), p("entity_ref"))), l(")")),
                    p("entity_ref")
                )),
                .init(name: "account_targets", expression: any(
                    seq(l("("), p("account_ref"), many(seq(l(","), p("account_ref"))), l(")")),
                    p("account_ref")
                )),
                .init(name: "line_body", expression: seq(
                    l("{"), many(any(p("amount"), p("inventory_change"), p("inventory"))), l("}")
                )),
                .init(name: "amount", expression: seq(
                    .field("direction", any(l("debit"), l("credit"), l("dr"), l("cr"))), l("="),
                    .field("value", t("number"))
                )),
                .init(name: "inventory_change", expression: seq(
                    .field("mutation", any(
                        l("adding"), l("addition"), l("add"), l("removing"), l("reduction"), l("remove"), l("rm")
                    )),
                    l("="), .field("count", t("number"))
                )),
                .init(name: "inventory", expression: block(
                    "inventory",
                    p("inventory_change"),
                    seq(l("mutation"), l("="), .field("mutation", t("identifier"))),
                    seq(l("count"), l("="), .field("count", t("number")))
                )),
                .init(name: "posting", expression: seq(
                    any(l("posting"), l("line")), l("{"),
                    many(any(
                        seq(l("entity"), l("="), any(seq(l("("), p("entity_ref"), l(")")), p("entity_ref"))),
                        seq(l("account"), l("="), p("account_ref")),
                        p("amount"),
                        p("inventory")
                    )),
                    l("}")
                )),
                .init(name: "transactions", expression: block(
                    "transactions",
                    seq(l("ref"), .field("id", t("number")), many(seq(l(","), opt(.field("id", t("number"))))))
                )),
                .init(name: "vat", expression: block(
                    "vat",
                    seq(l("kind"), l("="), .field("kind", any(t("identifier"), t("quoted")))),
                    p("vat_period")
                )),
                .init(name: "vat_period", expression: block(
                    "period",
                    seq(.field("unit", any(l("year"), l("quarter"))), l("="),
                        .field("value", any(t("number"), t("identifier"), t("quoted"))))
                )),
                .init(name: "mistake", expression: block("mistake", t("free_text"), p("resolvable"))),
                .init(name: "resolvable", expression: block(
                    "resolvable",
                    seq(.field("side", any(l("payable"), l("receivable"))), l("="), .field("value", t("number")))
                )),
                .init(name: "select", expression: block(
                    "select",
                    seq(l("group"), l("="), .field("group", any(t("identifier"), t("quoted"), t("number"))))
                )),
            ] + shared,
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }
}
