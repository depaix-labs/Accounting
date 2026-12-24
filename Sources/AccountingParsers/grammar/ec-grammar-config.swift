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
        static let file = block("source_file", keyword: "settings") {
            entry.once("entry block")
            aggregation.once("aggregation block")
            statementData.atMostOnce("statement_data block")
            checks.atMostOnce("checks block")
        }

        static let checks = block("checks") {
            setting("zero_amounts", "warnings_as_errors", to: configured)
        }

        static let entry = block("entry_settings", keyword: "entry") {
            Grammar.assignment("default_timezone", identifier.field("timezone")).once("default_timezone")
        }

        static let aggregation = block("aggregation") {
            Grammar.assignment("include_previous_periods", configured.field("previous")).once("include_previous_periods")
            chart.once("chart block")
        }

        static let chart = block("chart") {
            Group { "find"; identifier.field("find") }.once()
            version.once()
        }

        static let version = block("version") { required("major", "minor", to: configured) }

        // MARK: Statements

        static let statementData = block("statement_data") {
            company.atMostOnce("company block")
            equity.atMostOnce("equity block")
        }

        static let company = block("company") {
            setting("name", "legal_form", "kvk", "rsin", "btw", "contact", to: configured)
            address.atMostOnce("address block")
        }

        static let address = block("address") {
            setting("street", "number", "area_code", "city", to: configured)
        }

        static let equity = block("equity") {
            setting("preset", "profit_split", to: Either { identifier; number })
            view
        }

        static let view = block("view") {
            Group { "use"; "alias"; Either { identifier; number }.field("alias") }.once()
            section
        }

        static let section = block("section") {
            Grammar.literal("standard").field("standard").atMostOnce("standard marker")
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
                    Grammar.braces { Either { rowOption; member }.statements() }
                }
                Shared.entityRef
            }
        }

        static let rowOptions = Rule("row_options") {
            Grammar.braces { rowOption.statements() }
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

        static let account = block("account") {
            Group { "use"; "code"; number.field("code") }.once()
            freeText.atMostOnce("label")
            setting("label", to: quoted)
            setting("direction", to: identifier)
            setting("level", to: number)
            identifiers.atMostOnce("identifiers block")
            applicability.atMostOnce("applicability block")
        }

        static let identifiers = block("identifiers") { setting("rgs", "omslag", to: configured) }

        static let applicability = block("applicability") {
            setting("zzp", "ez", "bv", "svc", "branche", to: configured)
        }
    }
}
