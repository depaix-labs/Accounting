import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// `entries/**.ec`: a list of `entry { … }`.
    public static func entries() throws -> Grammar.Language {
        try Grammar.Language(
            name: "ec_entries",
            start: Entries.file,
            terminals: terminals,
            extras: extras,
            word: identifier
        )
    }

    enum Entries {
        static let file = Rule("source_file") { entry.many() }

        static let entry = Block("entry") { item }

        static let item = Rule("entry_item") {
            Either {
                id; timezone; dateField; history; sort
                freeText
                forLine; inLine; posting; transactions
                vat
                Shared.metadata
                mistake; select
            }
        }

        static let id = Rule("id_field") {
            "id"
            "="
            number.field("value")
        }

        static let timezone = Rule("timezone_field") {
            "timezone"
            Grammar.braces { identifier.field("value") }
        }

        /// An entry's date has `=` or `infer`; without either it is refused, as before.
        static let dateField = Rule("date_field") {
            "date"
            Either {
                Group { "="; Shared.dateValue }
                Group { "infer"; number.field("infer") }
            }
        }

        static let sort = Rule("sort_field") {
            "sort"
            identifier.field("value")
        }

        static let history = Block("history") { historyEvent }

        static let historyEvent = Rule("history_event") {
            Either { "recorded"; "corrected"; "adjusted" }.field("kind")
            Grammar.braces { Either { dateField; freeText }.many() }
        }

        // MARK: Lines

        static let forLine = Rule("for_line") {
            "for"
            entityTargets
            "in"
            accountTargets
            lineBody
        }

        static let inLine = Rule("in_line") {
            "in"
            accountTargets
            Either {
                Grammar.braces { inMember.many() }
                inMember
            }
        }

        static let inMember = Rule("in_member") {
            "for"
            entityTargets
            lineBody
        }

        static let entityTargets = Rule("entity_targets") { oneOrMore(Shared.entityRef) }
        static let accountTargets = Rule("account_targets") { oneOrMore(Shared.accountRef) }

        /// `a` or `(a, b)`.
        static func oneOrMore(_ target: Rule) -> Either {
            Either {
                Grammar.parentheses { target.separated(by: ",") }
                target
            }
        }

        static let lineBody = Rule("line_body") {
            Grammar.braces { Either { amount; inventoryChange; inventory }.many() }
        }

        static let amount = Rule("amount") {
            Either { "debit"; "credit"; "dr"; "cr" }.field("direction")
            "="
            number.field("value")
        }

        static let inventoryChange = Rule("inventory_change") {
            Either { "adding"; "addition"; "add"; "removing"; "reduction"; "remove"; "rm" }.field("mutation")
            "="
            number.field("count")
        }

        static let inventory = Block("inventory") {
            inventoryChange
            Grammar.assignment("mutation", identifier.field("mutation"))
            Grammar.assignment("count", number.field("count"))
        }

        static let posting = Rule("posting") {
            Either { "posting"; "line" }
            Grammar.braces {
                Either {
                    Group {
                        "entity"
                        "="
                        Either { Grammar.parentheses { Shared.entityRef }; Shared.entityRef }
                    }
                    Grammar.assignment("account", Shared.accountRef)
                    amount
                    inventory
                }.many()
            }
        }

        // MARK: Links and tax

        static let transactions = Block("transactions") {
            Group {
                "ref"
                number.field("id")
                Group { ","; number.field("id").optional() }.many()
            }
        }

        static let vat = Block("vat") {
            Grammar.assignment("kind", Either { identifier; quoted }.field("kind"))
            vatPeriod
        }

        static let vatPeriod = Block("vat_period", keyword: "period") {
            Group {
                Either { "year"; "quarter" }.field("unit")
                "="
                Either { number; identifier; quoted }.field("value")
            }
        }

        static let mistake = Block("mistake") {
            freeText
            resolvable
        }

        static let resolvable = Block("resolvable") {
            Group {
                Either { "payable"; "receivable" }.field("side")
                "="
                number.field("value")
            }
        }

        static let select = Block("select") {
            Grammar.assignment("group", Either { identifier; quoted; number }.field("group"))
        }
    }
}
