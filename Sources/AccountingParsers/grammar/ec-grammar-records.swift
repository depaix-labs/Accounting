import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// `changes/**.ec`: a list of `change { … }`.
    public static func changes() throws -> Grammar.Language {
        try language("ec_changes", Changes.file)
    }

    enum Changes {
        static let file = Rule("source_file") { change.many() }

        static let change = block("change") {
            Records.shared
            references
            resolves
            Records.entityReferences
        }

        static let references = Rule("references") {
            Either { "entries"; "transactions"; "follows" }.field("name")
            Records.list("ref", number.field("id"))
        }

        static let resolves = Rule("resolves") {
            "resolves"
            Records.list("issue", number.field("id"))
        }
    }

    /// `issues/**.ec`: a list of `issue { … }`.
    public static func issues() throws -> Grammar.Language {
        try language("ec_issues", Issues.file)
    }

    enum Issues {
        static let file = Rule("source_file") { issue.many() }

        static let issue = block("issue") {
            Records.shared
            references
            Records.entityReferences
            check
        }

        /// `check { figure = …; period { year = 2025; quarter = 3 }; against = calculation; difference = -7.15 }`
        static let check = block("check") {
            Grammar.assignment("figure", identifier.field("figure")).once()
            Grammar.assignment("owner", Shared.entityRef).atMostOnce("owner")
            checkPeriod.once("period")
            against.once("against")
            Group { "difference"; "="; signedAmount }.once("difference")
        }

        static let checkPeriod = block("check_period", keyword: "period") {
            required("year", to: number)
            setting("quarter", "month", to: number)
        }

        static let against = Rule("against") {
            "against"
            Either {
                Group { "="; identifier.field("calculation") }
                Grammar.braces { stated.statements() }
            }
        }

        static let stated = Rule("stated") {
            Either {
                Grammar.assignment("source", quoted.field("source"))
                Group { "amount"; "="; signedAmount }
            }
        }

        static let signedAmount = Rule("signed_amount") {
            Group { minus }.optional()
            number.field("amount")
        }

        static let minus = Rule("minus") { "-" }

        static let references = Rule("references") {
            Either { "entries"; "transactions"; "changes" }.field("name")
            Records.list("ref", number.field("id"))
        }
    }

    /// What changes and issues share.
    enum Records {
        static let shared = Either {
            Grammar.assignment("id", number.field("id")).once()
            Grammar.assignment("date", Shared.dateValue).once("date")
            Grammar.assignment("kind", identifier.field("kind")).once()
            freeText.once("details")
        }

        static let entityReferences = Rule("entity_references") {
            "entities"
            list("ref", Shared.entityRef)
        }

        /// `{ ref 1, 2; ref 3 }`
        static func list(_ keyword: String, _ target: some Grammar.Composable) -> Grammar.Fragment {
            Grammar.braces { Group { keyword; target.separated(by: ",") }.statements() }
        }
    }

    /// `transactions/**.ec`: a list of `transaction { … }`.
    public static func transactions() throws -> Grammar.Language {
        try language("ec_transactions", Transactions.file, terminals: terminals + [punctuation])
    }

    enum Transactions {
        static let file = Rule("source_file") { transaction.many() }

        static let word = Either { identifier; quoted }
        static let value = Either { number; identifier; quoted }

        static let transaction = block("transaction") {
            Grammar.assignment("id", number.field("id")).once()
            Entries.dateField.once("date")
            Grammar.assignment("source", word.field("source")).once()
            Grammar.assignment("status", word.field("status")).atMostOnce()
            identifiers.atMostOnce("identifiers block")
            amount.once("amount block")
            freeText.atMostOnce("details")
            counterparty.atMostOnce()
            Shared.metadata.atMostOnce("metadata block")
        }

        static let identifiers = block("identifiers") {
            setting("platform_account_id", "platform_transaction_id", to: value)
        }

        static let amount = block("amount") {
            required("currency", "gross", to: value)
            setting("fee", "net", to: value)
        }

        /// Read like metadata: name = words or { words }, iban = …, bic = ….
        static let counterparty = Block("counterparty") { Shared.metaToken }
    }

    /// `documents/**.ec`: a list of `document { … }`, plain fields and blocks.
    public static func documents() throws -> Grammar.Language {
        try language("ec_documents", Documents.file)
    }

    enum Documents {
        static let file = Rule("source_file") { document.many() }

        static let value = Either { quoted; ECGrammar.date; number; identifier }

        static let document = block("document") {
            required("id", "kind", to: value)
            setting(
                "title", "subtitle", "recipient", "subject_prefix",
                "sender_name", "sender_role", "place", "plaats", "footer_note", "date",
                to: value
            )
            for name in ["periods", "footer_lines", "administrator_lines"] {
                Block(name) { value.field("item") }.atMostOnce("\(name) block")
            }
            assets.atMostOnce("assets block")
            metaRow; section; discrepancy; attachments; signature
        }

        /// `paragraph = …`, as often as there are paragraphs.
        static func repeated(_ key: String) -> Group { Grammar.assignment(key, value.field(key)) }

        static let assets = block("assets") {
            setting("signature_image_path", "signature_symbol", "logo_symbol", to: value)
        }
        static let metaRow = block("meta_row") { required("label", "value", to: value) }
        static let section = block("section") {
            setting("header", "template", to: value)
            repeated("paragraph")
        }
        static let discrepancy = block("discrepancy") {
            required("heading", to: value)
            setting("label", to: value)
            repeated("paragraph")
        }
        static let signature = block("signature") { setting("include_image", "include_date", to: value) }

        static let attachments = block("attachments") {
            setting("title", to: value)
            repeated("item")
            group
        }

        static let group = block("group") { repeated("item") }
    }
}
