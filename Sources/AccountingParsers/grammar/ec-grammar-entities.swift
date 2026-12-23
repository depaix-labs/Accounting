import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// `config/entities/**.ec`: a list of `entity { … }`.
    public static func entities() throws -> Grammar.Language {
        try language("ec_entities", Entities.file)
    }

    enum Entities {
        static let file = Rule("source_file") { entity.many() }

        static let entity = Block("entity") { item }

        static let item = Rule("entity_item") {
            Either {
                useAlias; type; domain; content
                ownership; rollforward
                "collapses"
                freeText
                Shared.metadata
                depreciation; variant; unit
            }
        }

        static let useAlias = Rule("use_alias") {
            "use"
            "alias"
            Either { Grammar.parentheses { Shared.path }; Shared.path }
        }

        static let type = Rule("type_directive") {
            "type"
            identifier.field("value")
        }

        static let domain = Rule("domain_directive") {
            "domain"
            identifier.field("value")
        }

        static let content = Block("content") {
            Group {
                Grammar.assignment(Shared.path, number.field("value"))
                Grammar.literal(",").optional()
            }
        }

        // MARK: Ownership

        static let ownership = Block("ownership") {
            ownershipDate
            ownershipShare
        }

        static let ownershipDate = Rule("ownership_date") {
            Either { "effective_date"; "date" }
            Either { Group { "="; Shared.dateValue }; Shared.dateValue }
        }

        static let ownershipShare = Rule("ownership_share") {
            "percentage"
            Grammar.literal("=").optional()
            number.field("value")
        }

        static let rollforward = Block("rollforward") { change }

        static let change = Block("change") {
            ownershipDate
            ownershipShare
            freeText
            divide
        }

        static let divide = Block("divide") { division }

        static let division = Rule("division") {
            Either {
                Group {
                    "to"
                    Grammar.parentheses { Shared.entityRef }
                    "="
                    number.field("value")
                }
                Group {
                    dividePath
                    Grammar.parentheses { number.field("value") }
                }
            }
        }

        static let dividePath = Rule("divide_path") {
            identifier.field("segment")
            Group { Either { "."; "->" }; identifier.field("segment") }.many()
        }

        // MARK: Depreciation

        static let depreciation = Block("depreciation") {
            Grammar.assignment("method", identifier.field("method"))
            Grammar.assignment(Either { "useful_life_years"; "useful_life" }, number.field("life"))
            residual
            Grammar.assignment("account", Shared.accountRef.field("account"))
            Grammar.assignment(Either { "contra"; "contra_account" }, Shared.accountRef.field("contra"))
            Grammar.literal("rollforward").field("rollforward")
        }

        static let residual = Rule("residual") {
            Either {
                "residual_percent"; "residual_percentage"
                "residual_value"; "residual"; "salvage_value"
            }.field("name")
            Either {
                Group { "="; number.field("value") }
                Grammar.braces {
                    Grammar.assignment(
                        Either { "percent"; "percentage"; "amount"; "value" }.field("unit"),
                        number.field("value")
                    ).many()
                }
            }
        }

        // MARK: Variants and units

        static let aliasUse = Group { "use"; "alias"; Shared.aliasRun }
        static let owner = Group { "of"; Shared.aliasRun.field("owner") }

        static let variant = Block("variant") {
            aliasUse; Shared.metadata; freeText; subvariant
        } header: {
            Shared.aliasRun.optional()
        }

        static let subvariant = Block("subvariant") {
            aliasUse; Shared.metadata; freeText; trait
        } header: {
            Shared.aliasRun.optional()
        }

        static let trait = Block("trait") {
            aliasUse; Shared.metadata; freeText
        } header: {
            Shared.aliasRun.optional()
        }

        static let unit = Block("unit") {
            aliasUse; owner
            freeText; Shared.metadata
            profile; depreciation; kia
        } header: {
            owner.optional()
            Shared.aliasRun.optional()
        }

        static let profile = Block("profile") {
            Group { "acquisition"; acquisition }
            Group { "disposal"; disposal }
            Group { Either { "acquisition_date"; "commission_date" }.field("date"); Shared.dateBlock }
            Group { "valuation"; valuation }
        }

        static let acquisition = Rule("acquisition") {
            Grammar.braces {
                Either {
                    Group { Either { "date"; "effective_date"; "acquisition_date" }; Shared.dateBlock }
                    Grammar.assignment("entry", number.field("entry"))
                    Grammar.assignment("account", Shared.accountRef)
                    Group { "valuation"; valuation }
                }.many()
            }
        }

        static let disposal = Rule("disposal") {
            Grammar.braces {
                Either {
                    Group { "date"; Shared.dateBlock }
                    Grammar.assignment("entry", number.field("entry"))
                    Grammar.assignment("account", Shared.accountRef.field("account"))
                    Grammar.assignment("contra", Shared.accountRef.field("contra"))
                    Grammar.assignment("result", Shared.accountRef.field("result"))
                }.many()
            }
        }

        static let valuation = Rule("valuation") {
            Grammar.braces { Group { "acquisition_cost"; cost }.many() }
        }

        static let cost = Rule("cost") {
            Grammar.braces {
                Grammar.assignment(Either { "direct"; "indirect" }.field("part"), number.field("value")).many()
            }
        }

        static let kia = Block("kia") {
            Group { "shares"; shares }
            Group { "excluded"; Shared.words.field("excluded") }
        }

        static let shares = Rule("shares") {
            Grammar.braces { shareKind.many() }
        }

        static let shareKind = Rule("share_kind") {
            Either { "percentage"; "amount" }.field("kind")
            Grammar.braces { Grammar.assignment(Shared.entityRef, number.field("value")).many() }
        }
    }
}
