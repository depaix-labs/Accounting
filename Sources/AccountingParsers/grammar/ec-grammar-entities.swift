import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// `config/entities/**.ec`: a list of `entity { … }`.
    public static func entities() throws -> Grammar.Language {
        try language("ec_entities", Entities.file)
    }

    enum Entities {
        static let file = Rule("source_file") { entity.many() }

        static let entity = Block("entity") {
            useAlias.once("alias: use alias <class[.family].alias>")
            type.atMostOnce("type")
            domain.atMostOnce("domain")
            content
            ownership.atMostOnce("ownership block")
            rollforward.atMostOnce("rollforward block")
            "collapses"
            freeText
            Shared.metadata
            depreciation.atMostOnce("depreciation block")
            variant
            unit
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
            ownershipDate.once("effective_date")
            ownershipShare.once("percentage")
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
            ownershipDate.once("effective_date")
            ownershipShare.once("percentage")
            freeText.atMostOnce("details")
            divide.atMostOnce("divide block")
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
            Grammar.assignment("method", identifier.field("method")).once()
            Grammar.assignment(Either { "useful_life_years"; "useful_life" }, number.field("life")).once("useful_life")
            residual.atMostOnce("residual value")
            Grammar.assignment("account", Shared.accountRef.field("account")).once()
            Grammar.assignment(Either { "contra"; "contra_account" }, Shared.accountRef.field("contra")).once("contra account")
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
        static let metadata = Shared.metadata.atMostOnce("metadata block")

        static let variant = Block("variant") {
            aliasUse; metadata; freeText; subvariant
        } header: {
            Shared.aliasRun.optional()
        }

        static let subvariant = Block("subvariant") {
            aliasUse; metadata; freeText; trait
        } header: {
            Shared.aliasRun.optional()
        }

        static let trait = Block("trait") {
            aliasUse; metadata; freeText
        } header: {
            Shared.aliasRun.optional()
        }

        static let unit = Block("unit") {
            aliasUse
            owner.atMostOnce()
            freeText; metadata
            profile.atMostOnce("profile block")
            depreciation.atMostOnce("depreciation block")
            kia.atMostOnce("kia block")
        } header: {
            owner.optional()
            Shared.aliasRun.optional()
        }

        static let profile = Block("profile") {
            Group { "acquisition"; acquisition }
            Group { "disposal"; disposal }.atMostOnce()
            for name in ["acquisition_date", "commission_date"] {
                Group { Grammar.literal(name).field(name); Shared.dateBlock }.atMostOnce()
            }
            Group { "valuation"; valuation }.atMostOnce()
        }

        static let acquisition = Rule("acquisition") {
            Grammar.braces {
                Either {
                    Group { Either { "date"; "effective_date"; "acquisition_date" }; Shared.dateBlock }.atMostOnce("date")
                    setting("entry", to: number)
                    Grammar.assignment("account", Shared.accountRef).atMostOnce("account")
                    Group { "valuation"; valuation }.atMostOnce()
                }.many()
            }
        }

        static let disposal = Rule("disposal") {
            Grammar.braces {
                Either {
                    Group { "date"; Shared.dateBlock }.once("date")
                    Grammar.assignment("entry", number.field("entry")).once("entry that books it")
                    Grammar.assignment("account", Shared.accountRef.field("account")).once()
                    Grammar.assignment("contra", Shared.accountRef.field("contra")).once("contra account")
                    Grammar.assignment("result", Shared.accountRef.field("result")).once("result account")
                }.many()
            }
        }

        static let valuation = Rule("valuation") {
            Grammar.braces { Group { "acquisition_cost"; cost }.once("acquisition_cost").many() }
        }

        static let cost = Rule("cost") {
            Grammar.braces {
                Either { required("direct", to: number); setting("indirect", to: number) }.many()
            }
        }

        static let kia = Block("kia") {
            Group { "shares"; shares }.atMostOnce("shares block")
            Group { "excluded"; Shared.words.field("excluded") }.atMostOnce("excluded block")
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
