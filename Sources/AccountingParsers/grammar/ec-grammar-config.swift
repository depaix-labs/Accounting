import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// A value in a configuration file.
    static let configured = Either { quoted; number; identifier }

    /// `config/settings.ec`: one `settings { … }`.
    public static func settings() throws -> Grammar.Language {
        try language("ec_settings", Settings.file, terminals: terminals + [punctuation])
    }

    enum Settings {
        static let file = Block("source_file", keyword: "settings") { item }

        static let item = Rule("settings_item") {
            Either { entry; aggregation; statementData; checks }
        }

        static let checks = Block("checks") {
            setting("zero_amounts", "warnings_as_errors", to: configured)
        }

        static let entry = Block("entry_settings", keyword: "entry") {
            Grammar.assignment("default_timezone", identifier.field("timezone"))
        }

        static let aggregation = Block("aggregation") {
            Grammar.assignment("include_previous_periods", configured.field("previous"))
            chart
        }

        static let chart = Block("chart") {
            Group { "find"; identifier.field("find") }
            version
        }

        static let version = Block("version") { setting("major", "minor", to: configured) }

        // MARK: Statements

        static let statementData = Block("statement_data") {
            company
            equity
        }

        static let company = Block("company") {
            setting("name", "legal_form", "kvk", "rsin", "btw", "contact", to: configured)
            address
        }

        static let address = Block("address") {
            setting("street", "number", "area_code", "city", to: configured)
        }

        static let equity = Block("equity") {
            setting("preset", "profit_split", to: Either { identifier; number })
            view
        }

        static let view = Block("view") {
            Group { "use"; "alias"; Either { identifier; number }.field("alias") }
            section
        }

        static let section = Block("section") {
            Grammar.literal("standard").field("standard")
            row
        }

        static let row = Rule("row") {
            "row"
            Either {
                Group {
                    Grammar.literal("split").field("kind")
                    Shared.entityRef
                    number.field("share")
                    rowOptions.optional()
                }
                Group {
                    Grammar.literal("subtotal").field("kind")
                    Grammar.braces { Either { rowOption; member }.many() }
                }
                Shared.entityRef
            }
        }

        static let rowOptions = Rule("row_options") {
            Grammar.braces { rowOption.many() }
        }

        static let rowOption = Rule("row_option") {
            Either {
                freeText
                Grammar.assignment("label", quoted.field("label"))
                Grammar.assignment("include_in_sum", configured.field("include"))
            }
        }

        static let member = Rule("member") {
            "member"
            Shared.entityRef
            number.field("share")
        }
    }

    /// `config/accounts/**.ec`: accounts declared by hand, for a chart other than RGS.
    public static func accounts() throws -> Grammar.Language {
        try language("ec_accounts", Accounts.file)
    }

    enum Accounts {
        static let file = Rule("source_file") { account.many() }

        static let account = Block("account") {
            Group { "use"; "code"; number.field("code") }
            freeText
            Grammar.assignment("label", quoted.field("label"))
            Grammar.assignment("direction", identifier.field("direction"))
            Grammar.assignment("level", number.field("level"))
            identifiers
            applicability
        }

        static let identifiers = Block("identifiers") { setting("rgs", "omslag", to: configured) }

        static let applicability = Block("applicability") {
            setting("zzp", "ez", "bv", "svc", "branche", to: configured)
        }
    }
}
