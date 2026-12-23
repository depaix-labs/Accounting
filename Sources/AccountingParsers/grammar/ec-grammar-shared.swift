import enum Grammar.Grammar

extension ECGrammar {
    typealias Rule = Grammar.Rule
    typealias Block = Grammar.Block
    typealias Either = Grammar.Either
    typealias Group = Grammar.Group

    /// References, dates and the other pieces several files share.
    enum Shared {
        static let rules: [any Grammar.Definition] = [
            path, segment, wordRun, alias, entityRef, placeholder, accountRef, dateValue, aliasRun,
            words, dateBlock, datePart, metadata, metaToken, metaBlock,
        ]

        /// `objects.usable.vehicle#honda_crv`, `vehicle(honda_crv)`, `15_pro_max#rev2`
        static let path = Rule("path") {
            segment
            Group { Either { "."; "->" }; segment }.many()
        }

        static let segment = Rule("segment") {
            Either { identifier; wordRun }.field("name")
            Group { "#"; wordRun.field("variant") }.many()
            Group {
                Grammar.parentheses { alias.field("inner") }
                Group { "#"; wordRun.field("variant") }.many()
            }.optional()
        }

        static let wordRun = Rule("word_run") {
            Either { identifier; number }.some()
        }

        static let alias = Rule("alias") { wordRun.separated(by: "#") }

        static let entityRef = Rule("entity_ref") {
            Either {
                placeholder
                Grammar.parentheses { path }
                path
            }
        }

        static let placeholder = Rule("placeholder") {
            "placeholder"
            Grammar.parentheses { identifier.field("kind") }
        }

        static let accountRef = Rule("account_ref") {
            Either {
                Group { "account"; Grammar.parentheses { path } }
                Group { "account"; path }
                path
            }
        }

        static let dateValue = Rule("date_value") {
            Either { date; dateBlock }
        }

        /// A run of words that aren't keywords, joined: `20x4mm`, `iphone 15`. What the old parser
        /// read for an alias after `unit`, `variant` and `use alias` inside them.
        static let aliasRun = Rule("alias_run") {
            let run = Either { Grammar.pattern(nonKeyword); number }.some()
            Either {
                Grammar.parentheses { run }
                run
            }
        }

        /// Words joined with spaces: `kia { excluded { Passenger car } }`.
        static let words = Rule("words") {
            Grammar.braces {
                Either { quoted; date; number; identifier; "."; "#" }.many()
            }
        }

        static let dateBlock = Rule("date_block") {
            Grammar.braces { datePart.many() }
        }

        static let datePart = Rule("date_part") {
            Either { "year"; "month"; "day" }.field("unit")
            "="
            Either { number; identifier }.field("value")
        }

        /// Split into `key = value` pairs by the reader, the way the old parser did.
        static let metadata = Block("metadata") { metaToken }

        static let metaToken: Rule = .init("meta_token") {
            Either { freeText; quoted; date; number; identifier; "."; "#"; "="; ","; metaBlock }
        }

        static let metaBlock: Rule = .init("meta_block") {
            Grammar.braces { metaToken.many() }
        }
    }
}
