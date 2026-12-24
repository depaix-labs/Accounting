import enum Grammar.Grammar
import GrammarPrimitives

extension ECGrammar {
    /// `entries/**.ec`: a list of `entry { … }`.
    public static func entries() throws -> Grammar.Language {
        try language("ec_entries", Entries.file)
    }

    enum Entries {
        static let file = Rule("source_file") { entry.many() }

        static let entry = block("entry") {
            id.once("id")
            timezone.atMostOnce("timezone")
            dateField.once("date")
            history.atMostOnce()
            sort.atMostOnce("sort")
            freeText.atMostOnce("details")
            forLine; inLine; posting; transactions
            vat.atMostOnce("vat block")
            Shared.metadata
            mistake.atMostOnce()
            select.atMostOnce("select block")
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

        static let history = block("history") { historyEvent }

        static let historyEvent = Rule("history_event") {
            Either { "recorded"; "corrected"; "adjusted" }.field("kind")
            Grammar.braces {
                Either { dateField.once("date"); freeText.atMostOnce("details") }.statements()
            }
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
                Grammar.braces { inMember.statements() }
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

        /// Every amount is a line of its own: `{ debit = 10.00; debit = 2.50; credit = 1.00 }`.
        static let lineBody = Rule("line_body") {
            Grammar.braces { Either { amounts; inventoryChange; inventory }.statements() }
        }

        static let amounts = amount.atLeastOnce("amount: debit = … or credit = …")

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

        static let inventory = block("inventory") {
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
                    }.once("entity")
                    Grammar.assignment("account", Shared.accountRef).once("account")
                    amounts
                    inventory.atMostOnce("inventory adjustment")
                }.statements()
            }
        }

        // MARK: Links and tax

        static let transactions = block("transactions") {
            Group {
                "ref"
                number.field("id")
                Group { ","; number.field("id").optional() }.many()
            }
        }

        static let vat = block("vat") {
            Grammar.assignment("kind", Either { identifier; quoted }.field("kind")).atMostOnce()
            vatPeriod.once("period")
        }

        static let vatPeriod = block("vat_period", keyword: "period") {
            required("year", "quarter", to: Either { number; identifier; quoted })
        }

        static let mistake = block("mistake") {
            freeText.atMostOnce("details")
            resolvable.atMostOnce("resolvable block")
        }

        static let resolvable = block("resolvable") {
            setting("payable", "receivable", to: number)
        }

        static let select = block("select") {
            Grammar.assignment("group", Either { identifier; quoted; number }.field("group"))
        }
    }
}
