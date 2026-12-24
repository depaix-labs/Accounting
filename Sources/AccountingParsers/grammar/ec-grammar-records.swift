import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// `changes/**.ec`: a list of `change { … }`.
    public static func changes() throws -> Grammar.Language {
        try language("ec_changes", Changes.file)
    }

    enum Changes {
        static let file = Rule("source_file") { change.many() }

        static let change = Block("change") { item }

        static let item = Rule("change_item") {
            Either {
                Grammar.assignment("id", number.field("id"))
                Grammar.assignment("date", Shared.dateValue)
                Grammar.assignment("kind", identifier.field("kind"))
                freeText
                references
                resolves
                Records.entityReferences
            }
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

        static let issue = Block("issue") { item }

        static let item = Rule("issue_item") {
            Either {
                Grammar.assignment("id", number.field("id"))
                Grammar.assignment("date", Shared.dateValue)
                Grammar.assignment("kind", identifier.field("kind"))
                freeText
                references
                Records.entityReferences
                check
            }
        }

        /// `check { figure = … period { year = 2025 quarter = 3 } against = calculation difference = -7.15 }`
        static let check = Block("check") {
            Grammar.assignment("figure", identifier.field("figure"))
            checkPeriod
            against
            Group { "difference"; "="; signedAmount }
        }

        static let checkPeriod = Block("check_period", keyword: "period") { periodPart }

        static let periodPart = Rule("period_part") {
            Either { "year"; "quarter"; "month" }.field("unit")
            "="
            number.field("value")
        }

        static let against = Rule("against") {
            "against"
            Either {
                Group { "="; identifier.field("calculation") }
                Grammar.braces { stated.many() }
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
        static let entityReferences = Rule("entity_references") {
            "entities"
            list("ref", Shared.entityRef)
        }

        /// `{ ref 1, 2 ref 3 }`
        static func list(_ keyword: String, _ target: some Grammar.Composable) -> Grammar.Fragment {
            Grammar.braces { Group { keyword; target.separated(by: ",") }.many() }
        }
    }

    /// `transactions/**.ec`: a list of `transaction { … }`.
    public static func transactions() throws -> Grammar.Language {
        try language("ec_transactions", Transactions.file, terminals: terminals + [punctuation])
    }

    enum Transactions {
        static let file = Rule("source_file") { transaction.many() }

        static let transaction = Block("transaction") { item }

        static let word = Either { identifier; quoted }
        static let value = Either { number; identifier; quoted }

        static let item = Rule("transaction_item") {
            Either {
                Grammar.assignment("id", number.field("id"))
                Entries.dateField
                Grammar.assignment("source", word.field("source"))
                Grammar.assignment("status", word.field("status"))
                identifiers
                amount
                freeText
                counterparty
                Shared.metadata
            }
        }

        static let identifiers = Block("identifiers") {
            setting("platform_account_id", "platform_transaction_id", to: value)
        }

        static let amount = Block("amount") {
            setting("currency", "gross", "fee", "net", to: value)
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

        static let document = Block("document") { item }

        static let value = Either { quoted; ECGrammar.date; number; identifier }

        static let item = Rule("document_item") {
            Either {
                setting(
                    "id", "kind", "title", "subtitle", "recipient", "subject_prefix",
                    "sender_name", "sender_role", "place", "plaats", "footer_note", "date",
                    to: value
                )
                Group {
                    Either { "periods"; "footer_lines"; "administrator_lines" }.field("list")
                    Grammar.braces { value.field("item").many() }
                }
                assets; metaRow; section; discrepancy; attachments; signature
            }
        }

        static let assets = Block("assets") {
            setting("signature_image_path", "signature_symbol", "logo_symbol", to: value)
        }
        static let metaRow = Block("meta_row") { setting("label", "value", to: value) }
        static let section = Block("section") { setting("header", "paragraph", "template", to: value) }
        static let discrepancy = Block("discrepancy") { setting("heading", "label", "paragraph", to: value) }
        static let signature = Block("signature") { setting("include_image", "include_date", to: value) }

        static let attachments = Block("attachments") {
            setting("title", "item", to: value)
            group
        }

        static let group = Block("group") { Grammar.assignment("item", value.field("value")) }
    }
}
