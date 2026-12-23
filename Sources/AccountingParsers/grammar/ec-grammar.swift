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
    static let quoted = Grammar.Terminal("quoted", .regex(#""([^"\\]|\\.)*""#), role: "string")
    static let identifier = Grammar.Terminal("identifier", .regex("[\\p{L}_][\\p{L}\\p{N}_/-]*"))
    static let lineComment = Grammar.Terminal("line_comment", .regex("//[^\\r\\n]*"), role: "comment")

    /// In the order the lexer tries them.
    static let terminals = [freeText, date, number, quoted, identifier, lineComment]

    /// Any whitespace, also a non-breaking space pasted in from elsewhere.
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

    static let extras: [E] = [.pattern("\\s+"), t("line_comment")]

    /// `Shared` as productions, for the languages below that are still written as such.
    static let shared: [Grammar.Production] = Shared.rules.map(\.rule.production)

    /// `config/entities/**.ec`: a list of `entity { … }`.
    public static func entities() throws -> Grammar.Language {
        let date = any(seq(l("="), p("date_value")), p("date_value"))
        return try Grammar.Language(
            name: "ec_entities",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(p("entity"))),
                .init(name: "entity", expression: block("entity", p("entity_item"))),
                .init(name: "entity_item", expression: any(
                    p("use_alias"), p("type_directive"), p("domain_directive"), p("content"),
                    p("ownership"), p("rollforward"), l("collapses"), t("free_text"), p("metadata"),
                    p("depreciation"), p("variant"), p("unit")
                )),
                .init(name: "use_alias", expression: seq(l("use"), l("alias"), any(seq(l("("), p("path"), l(")")), p("path")))),
                .init(name: "type_directive", expression: seq(l("type"), .field("value", t("identifier")))),
                .init(name: "domain_directive", expression: seq(l("domain"), .field("value", t("identifier")))),
                .init(name: "content", expression: block(
                    "content",
                    seq(p("path"), l("="), .field("value", t("number")), opt(l(",")))
                )),
                .init(name: "ownership", expression: block("ownership", p("ownership_date"), p("ownership_share"))),
                .init(name: "ownership_date", expression: seq(any(l("effective_date"), l("date")), date)),
                .init(name: "ownership_share", expression: seq(l("percentage"), opt(l("=")), .field("value", t("number")))),
                .init(name: "rollforward", expression: block("rollforward", p("change"))),
                .init(name: "change", expression: block(
                    "change", p("ownership_date"), p("ownership_share"), t("free_text"), p("divide")
                )),
                .init(name: "divide", expression: block("divide", p("division"))),
                .init(name: "division", expression: any(
                    seq(l("to"), l("("), p("entity_ref"), l(")"), l("="), .field("value", t("number"))),
                    seq(p("divide_path"), l("("), .field("value", t("number")), l(")"))
                )),
                .init(name: "divide_path", expression: seq(
                    .field("segment", t("identifier")),
                    many(seq(any(l("."), l("->")), .field("segment", t("identifier"))))
                )),
                .init(name: "depreciation", expression: block(
                    "depreciation",
                    seq(l("method"), l("="), .field("method", t("identifier"))),
                    seq(any(l("useful_life_years"), l("useful_life")), l("="), .field("life", t("number"))),
                    p("residual"),
                    seq(l("account"), l("="), .field("account", p("account_ref"))),
                    seq(any(l("contra"), l("contra_account")), l("="), .field("contra", p("account_ref"))),
                    .field("rollforward", l("rollforward"))
                )),
                .init(name: "residual", expression: seq(
                    .field("name", any(
                        l("residual_percent"), l("residual_percentage"),
                        l("residual_value"), l("residual"), l("salvage_value")
                    )),
                    any(
                        seq(l("="), .field("value", t("number"))),
                        seq(l("{"), many(seq(
                            .field("unit", any(l("percent"), l("percentage"), l("amount"), l("value"))),
                            l("="), .field("value", t("number"))
                        )), l("}"))
                    )
                )),
                .init(name: "variant", expression: seq(
                    l("variant"), opt(p("alias_run")), l("{"),
                    many(any(seq(l("use"), l("alias"), p("alias_run")), p("metadata"), t("free_text"), p("subvariant"))),
                    l("}")
                )),
                .init(name: "subvariant", expression: seq(
                    l("subvariant"), opt(p("alias_run")), l("{"),
                    many(any(seq(l("use"), l("alias"), p("alias_run")), p("metadata"), t("free_text"), p("trait"))),
                    l("}")
                )),
                .init(name: "trait", expression: seq(
                    l("trait"), opt(p("alias_run")), l("{"),
                    many(any(seq(l("use"), l("alias"), p("alias_run")), p("metadata"), t("free_text"))),
                    l("}")
                )),
                .init(name: "unit", expression: seq(
                    l("unit"), opt(seq(l("of"), .field("owner", p("alias_run")))), opt(p("alias_run")), l("{"),
                    many(any(
                        seq(l("use"), l("alias"), p("alias_run")),
                        seq(l("of"), .field("owner", p("alias_run"))),
                        t("free_text"), p("metadata"), p("profile"), p("depreciation"), p("kia")
                    )),
                    l("}")
                )),
                .init(name: "profile", expression: block(
                    "profile",
                    seq(l("acquisition"), p("acquisition")),
                    seq(l("disposal"), p("disposal")),
                    seq(.field("date", any(l("acquisition_date"), l("commission_date"))), p("date_block")),
                    seq(l("valuation"), p("valuation"))
                )),
                .init(name: "acquisition", expression: seq(l("{"), many(any(
                    seq(any(l("date"), l("effective_date"), l("acquisition_date")), p("date_block")),
                    seq(l("entry"), l("="), .field("entry", t("number"))),
                    seq(l("account"), l("="), p("account_ref")),
                    seq(l("valuation"), p("valuation"))
                )), l("}"))),
                .init(name: "disposal", expression: seq(l("{"), many(any(
                    seq(l("date"), p("date_block")),
                    seq(l("entry"), l("="), .field("entry", t("number"))),
                    seq(l("account"), l("="), .field("account", p("account_ref"))),
                    seq(l("contra"), l("="), .field("contra", p("account_ref"))),
                    seq(l("result"), l("="), .field("result", p("account_ref")))
                )), l("}"))),
                .init(name: "valuation", expression: seq(l("{"), many(seq(l("acquisition_cost"), p("cost"))), l("}"))),
                .init(name: "cost", expression: seq(l("{"), many(seq(
                    .field("part", any(l("direct"), l("indirect"))), l("="), .field("value", t("number"))
                )), l("}"))),
                .init(name: "kia", expression: block(
                    "kia",
                    seq(l("shares"), p("shares")),
                    seq(l("excluded"), .field("excluded", p("words")))
                )),
                .init(name: "shares", expression: seq(l("{"), many(p("share_kind")), l("}"))),
                .init(name: "share_kind", expression: seq(
                    .field("kind", any(l("percentage"), l("amount"))), l("{"),
                    many(seq(p("entity_ref"), l("="), .field("value", t("number")))),
                    l("}")
                )),
            ] + shared,
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }

    /// `changes/**.ec`: a list of `change { … }`.
    public static func changes() throws -> Grammar.Language {
        func references(_ item: E) -> E {
            seq(l("{"), many(seq(l("ref"), item, many(seq(l(","), item)))), l("}"))
        }

        return try Grammar.Language(
            name: "ec_changes",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(p("change"))),
                .init(name: "change", expression: block("change", p("change_item"))),
                .init(name: "change_item", expression: any(
                    seq(l("id"), l("="), .field("id", t("number"))),
                    seq(l("date"), l("="), p("date_value")),
                    seq(l("kind"), l("="), .field("kind", t("identifier"))),
                    t("free_text"),
                    p("references"),
                    p("entity_references")
                )),
                .init(name: "references", expression: seq(
                    .field("name", any(l("entries"), l("transactions"), l("follows"), l("resolves"))),
                    references(.field("id", t("number")))
                )),
                .init(name: "entity_references", expression: seq(l("entities"), references(p("entity_ref")))),
            ] + shared,
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }

    /// `transactions/**.ec`: a list of `transaction { … }`.
    public static func transactions() throws -> Grammar.Language {
        try Grammar.Language(
            name: "ec_transactions",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(p("transaction"))),
                .init(name: "transaction", expression: block("transaction", p("transaction_item"))),
                .init(name: "transaction_item", expression: any(
                    seq(l("id"), l("="), .field("id", t("number"))),
                    p("date_field"),
                    seq(l("source"), l("="), .field("source", any(t("identifier"), t("quoted")))),
                    seq(l("status"), l("="), .field("status", any(t("identifier"), t("quoted")))),
                    p("identifiers"),
                    p("amount"),
                    t("free_text"),
                    p("counterparty"),
                    p("metadata")
                )),
                .init(name: "date_field", expression: seq(l("date"), any(
                    seq(l("="), p("date_value")),
                    seq(l("infer"), .field("infer", t("number")))
                ))),
                .init(name: "identifiers", expression: block(
                    "identifiers",
                    seq(.field("key", any(l("platform_account_id"), l("platform_transaction_id"))), l("="),
                        .field("value", any(t("number"), t("identifier"), t("quoted"))))
                )),
                .init(name: "amount", expression: block(
                    "amount",
                    seq(.field("key", any(l("currency"), l("gross"), l("fee"), l("net"))), l("="),
                        .field("value", any(t("number"), t("identifier"), t("quoted"))))
                )),
                // Read like metadata: name = words or { words }, iban = …, bic = ….
                .init(name: "counterparty", expression: block("counterparty", p("meta_token"))),
            ] + shared,
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }

    /// `config/settings.ec`: one `settings { … }`.
    public static func settings() throws -> Grammar.Language {
        let value = any(t("quoted"), t("number"), t("identifier"))
        return try Grammar.Language(
            name: "ec_settings",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: block("settings", p("settings_item"))),
                .init(name: "settings_item", expression: any(p("entry_settings"), p("aggregation"), p("statement_data"), p("checks"))),
                .init(name: "checks", expression: block(
                    "checks",
                    seq(.field("key", any(l("zero_amounts"), l("warnings_as_errors"))), l("="), .field("value", value))
                )),
                .init(name: "entry_settings", expression: block(
                    "entry", seq(l("default_timezone"), l("="), .field("timezone", t("identifier")))
                )),
                .init(name: "aggregation", expression: block(
                    "aggregation",
                    seq(l("include_previous_periods"), l("="), .field("previous", value)),
                    p("chart")
                )),
                .init(name: "chart", expression: block(
                    "chart",
                    seq(l("find"), .field("find", t("identifier"))),
                    p("version")
                )),
                .init(name: "version", expression: block(
                    "version", seq(.field("key", any(l("major"), l("minor"))), l("="), .field("value", value))
                )),
                .init(name: "statement_data", expression: block("statement_data", p("company"), p("equity"))),
                .init(name: "company", expression: block(
                    "company",
                    seq(.field("key", any(l("name"), l("legal_form"), l("kvk"), l("rsin"), l("btw"), l("contact"))),
                        l("="), .field("value", value)),
                    p("address")
                )),
                .init(name: "address", expression: block(
                    "address",
                    seq(.field("key", any(l("street"), l("number"), l("area_code"), l("city"))), l("="), .field("value", value))
                )),
                .init(name: "equity", expression: block(
                    "equity",
                    seq(.field("key", any(l("preset"), l("profit_split"))), l("="), .field("value", any(t("identifier"), t("number")))),
                    p("view")
                )),
                .init(name: "view", expression: block(
                    "view",
                    seq(l("use"), l("alias"), .field("alias", any(t("identifier"), t("number")))),
                    p("section")
                )),
                .init(name: "section", expression: block("section", .field("standard", l("standard")), p("row"))),
                .init(name: "row", expression: seq(l("row"), any(
                    seq(.field("kind", l("split")), p("entity_ref"), .field("share", t("number")), opt(p("row_options"))),
                    seq(.field("kind", l("subtotal")), l("{"), many(any(p("row_option"), p("member"))), l("}")),
                    p("entity_ref")
                ))),
                .init(name: "row_options", expression: seq(l("{"), many(p("row_option")), l("}"))),
                .init(name: "row_option", expression: any(
                    t("free_text"),
                    seq(l("label"), l("="), .field("label", t("quoted"))),
                    seq(l("include_in_sum"), l("="), .field("include", value))
                )),
                .init(name: "member", expression: seq(l("member"), p("entity_ref"), .field("share", t("number")))),
            ] + shared,
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }

    /// `documents/**.ec`: a list of `document { … }`, plain fields and blocks.
    public static func documents() throws -> Grammar.Language {
        let scalar = any(t("quoted"), t("date"), t("number"), t("identifier"))
        func fields(_ name: String, _ keys: String...) -> Grammar.Production {
            .init(name: name, expression: block(
                name, seq(.field("key", .choice(keys.map(l))), l("="), .field("value", scalar))
            ))
        }
        return try Grammar.Language(
            name: "ec_documents",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(p("document"))),
                .init(name: "document", expression: block("document", p("document_item"))),
                .init(name: "document_item", expression: any(
                    seq(.field("key", any(
                        l("id"), l("kind"), l("title"), l("subtitle"), l("recipient"), l("subject_prefix"),
                        l("sender_name"), l("sender_role"), l("place"), l("plaats"), l("footer_note"), l("date")
                    )), l("="), .field("value", scalar)),
                    seq(.field("list", any(l("periods"), l("footer_lines"), l("administrator_lines"))),
                        l("{"), many(.field("item", scalar)), l("}")),
                    p("assets"), p("meta_row"), p("section"), p("discrepancy"), p("attachments"), p("signature")
                )),
                fields("assets", "signature_image_path", "signature_symbol", "logo_symbol"),
                fields("meta_row", "label", "value"),
                fields("section", "header", "paragraph", "template"),
                fields("discrepancy", "heading", "label", "paragraph"),
                .init(name: "attachments", expression: block(
                    "attachments",
                    seq(.field("key", any(l("title"), l("item"))), l("="), .field("value", scalar)),
                    p("group")
                )),
                .init(name: "group", expression: block("group", seq(l("item"), l("="), .field("value", scalar)))),
                fields("signature", "include_image", "include_date"),
            ],
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }

    /// Only the words of `.ec`, for an editor: any order, also half written. Documents have no
    /// free-text blocks.
    public static func lexical(freeText: Bool) throws -> Grammar.Language {
        try Grammar.Language(
            name: freeText ? "ec_words" : "ec_words_plain",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(.choice(
                    (freeText ? [t("free_text")] : [])
                        + [t("date"), t("number"), t("quoted"), t("identifier")]
                        + ["{", "}", "(", ")", "->", ".", "=", ",", "#"].map(l)
                ))),
            ],
            terminals: freeText ? terminals : terminals.filter { $0.name != "free_text" },
            extras: extras,
            word: "identifier"
        )
    }

    /// `config/accounts/**.ec`: accounts declared by hand, for a chart other than RGS.
    public static func accounts() throws -> Grammar.Language {
        let value = any(t("quoted"), t("number"), t("identifier"))
        return try Grammar.Language(
            name: "ec_accounts",
            start: "source_file",
            productions: [
                .init(name: "source_file", expression: many(p("account"))),
                .init(name: "account", expression: block(
                    "account",
                    seq(l("use"), l("code"), .field("code", t("number"))),
                    t("free_text"),
                    seq(l("label"), l("="), .field("label", t("quoted"))),
                    seq(l("direction"), l("="), .field("direction", t("identifier"))),
                    seq(l("level"), l("="), .field("level", t("number"))),
                    p("identifiers"),
                    p("applicability")
                )),
                .init(name: "identifiers", expression: block(
                    "identifiers", seq(.field("key", any(l("rgs"), l("omslag"))), l("="), .field("value", value))
                )),
                .init(name: "applicability", expression: block(
                    "applicability",
                    seq(.field("key", any(l("zzp"), l("ez"), l("bv"), l("svc"), l("branche"))), l("="), .field("value", value))
                )),
            ],
            terminals: terminals,
            extras: extras,
            word: "identifier"
        )
    }
}
