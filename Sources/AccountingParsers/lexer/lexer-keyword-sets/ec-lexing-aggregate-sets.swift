import Foundation

public func aggregateLexingSets(flavor: EntryCompilerLexingFlavor) -> EntryCompilerLexingSets {
    let baseIdents: Set<String> = [
        "account",
        "entity",

        "reconcile",
        "pending",
    ]

    let global: Set<String> = [
        "id",
        "details",
        "date",
        "infer",
        "timezone",
        "true", "false",
        "reference",

        "placeholder",
    ]

    let shared: Set<String> = [
        "use",
        "code",
        "alias",
        "rollforward",
        "identifiers",
        "metadata",
        "amount",
        "currency",
    ]

    let date: Set<String> = [
        "year",
        "month",
        "day"
    ]

    let directions: Set<String> = [
        "debit", 
        "credit", 
    ]

    let entry: Set<String> = [
        "entry",
        "for", 
        "in",
        "sort",
        "dr", 
        "cr",
        "posting",
        "line",
        "transactions",
        "ref",

        "mistake", "resolvable", "payable", "receivable",   //  for mistakes block
        "select", "group",
        "history", "recorded", "corrected", "adjusted",
    ]

    let account: Set<String> = [
        // "account", // place as ident
        "label",
        "direction",
        "level",
        "applicability", "branche", "bv", "ez", "svc", "zzp",
        "rgs", "omslag"
    ]

    let entity: Set<String> = [
        // "entity", // place as ident
        "domain",
        "content",
        "variant", "subvariant", "trait",
        "collapses",
    ]
    
    let ownership: Set<String> = [
        "ownership",
        "change",
        "effective_date",
        "percentage",
    ]

    let asset: Set<String> = [
        "asset",
        "depreciation",
        "valuation",
        "acquisition_cost",
        "direct",
        "indirect",

        "commission_date",
        "method",
        "useful_life", 
        "residual_value",
        "linked_entry",
        "capex",

        "acquisition",
        "disposal",
        "acquisition_date",
    ]

    let transaction: Set<String> = [
        "transaction",
        "source",
        "gross",
        "name",
        "iban",
        "bic",
        "status",
        "platform_account_id",
        "platform_transaction_id",
        "counterparty"
    ]

    let inventory: Set<String> = [
        "inventory",

        "to",
        "from",

        "adding", "removing",
        "addition", "reduction",
        "add", "rm", "remove",
    ]

    let change: Set<String> = [
        "change",
        "kind",
        "entries",
        "transactions",
        "entities",
        "follows",
        "resolves",
        "issue",
        "ref",
    ]

    let issue: Set<String> = [
        "issue",
        "kind",
        "entries",
        "transactions",
        "entities",
        "changes",
        "ref",
        "check",
        "figure",
        "owner",
        "period",
        "quarter",
        "against",
        "calculation",
        "source",
        "amount",
        "difference",
    ]

    let settings: Set<String> = [
        "settings",
        "entry",

        "statement_data",
        "company",
        "address",
        "legal_form",
        "area_code",
        "kvk",
        "rsin",
        "btw",
        "contact",
        "nil"
    ]

    let aggregation: Set<String> = [
        "aggregation", 
        "chart",
        "find",
        "version",
        "major",
        "minor"
    ]

    let stringBlocks: Set<String> = [
        "details",
        "label",
        "reason",
        "display",
    ]

    @inline(__always)
    func union(_ sets: Set<String>...) -> Set<String> {
        sets.reduce(into: Set<String>()) { $0.formUnion($1) }
    }

    switch flavor {
    case .settings:
        let keywords = union(global, date, settings, aggregation)
        return .init(keywords: keywords, idents: [])

    case .accounts:
        // promote “account” only here
        var keywords = union(global, shared, date, account, ownership, asset, aggregation, directions)
        keywords.formUnion(["account"])
        // keep “entity” explicitly in idents (it will be ident by default, this just documents intent)
        let idents: Set<String> = ["entity"]
        return .init(keywords: keywords, idents: idents)

    case .entities:
        // promote “entity” only here
        var keywords = union(global, shared, date, entity, ownership, asset, aggregation)
        keywords.formUnion(["entity"])
        // keep “account” explicitly in idents
        let idents: Set<String> = ["account"]
        return .init(keywords: keywords, idents: idents)

    case .entries:
        // no “account” or “entity” as keywords here
        let keywords = union(global, shared, date, entry, inventory, aggregation, directions)
        let idents: Set<String> = baseIdents
        return .init(keywords: keywords, idents: idents)

    case .transactions:
        let keywords = union(global, shared, date, transaction, aggregation)
        let idents: Set<String> = ["account", "entity"]
        return .init(keywords: keywords, idents: idents)

    case .documents:
        let keywords = union(global, shared, date)
        let idents: Set<String> = baseIdents
        return .init(keywords: keywords, idents: idents)

    case .changes:
        let keywords = union(global, date, change)
        return .init(keywords: keywords, idents: baseIdents)

    case .issues:
        let keywords = union(global, date, issue)
        return .init(keywords: keywords, idents: baseIdents)

    case .string:
        return .init(keywords: stringBlocks, idents: [])

    case .fallback:
        let keywords = union(global, shared, date, entity, account, transaction, ownership, asset, aggregation)
        let idents: Set<String> = baseIdents
        return .init(keywords: keywords, idents: idents)
    }
}
