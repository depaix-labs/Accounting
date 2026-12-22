import Foundation

public struct EntryCompilerSettings: Codable, Sendable {
    public var entry: EntrySettings
    public var aggregation: AggregationSettings
    public var statementData: StatementDataSettings?
    public var checks: CheckSettings

    public init(
        entry: EntrySettings,
        aggregation: AggregationSettings,
        statementData: StatementDataSettings? = nil,
        checks: CheckSettings = .init()
    ) {
        self.entry = entry
        self.statementData = statementData
        self.aggregation = aggregation
        self.checks = checks
    }

    public func makeEquityRollforwardConfig(
        entity: BusinessEntity = .vof
    ) throws -> EquityRollforwardConfig {
        var cfg = EquityRollforwardConfig(entity: entity)

        if let plan = try statementData?.equity?.selectedDisplayPlan() {
            cfg.ownerDisplayPlan = plan
        }

        return cfg
    }
}

public struct EntrySettings: Codable, Sendable {
    public var defaultTimezone: TimeZone
    
    public init(
        defaultTimezone: TimeZone
    ) {
        self.defaultTimezone = defaultTimezone
    }
}

public struct AggregationSettings: Codable, Sendable {
    public var includePreviousPeriods: Bool
    public var chartFind: String            // e.g. "rgs"
    public var chartVersion: ChartVersion
    
    public init(
        includePreviousPeriods: Bool,
        chartFind: String,            // e.g. "rgs"
        chartVersion: ChartVersion
    ) {
        self.includePreviousPeriods = includePreviousPeriods
        self.chartFind = chartFind
        self.chartVersion = chartVersion
    }
}

public struct StatementDataSettings: Codable, Sendable {
    public var company: StatementCompanySettings?
    public var equity: StatementEquitySettings?

    public init(
        company: StatementCompanySettings? = nil,
        equity: StatementEquitySettings? = nil
    ) {
        self.company = company
        self.equity = equity
    }
}

public struct StatementCompanySettings: Codable, Sendable {
    public var name: String?
    public var legalForm: String?
    public var kvk: String?
    public var rsin: String?
    public var btw: String?
    public var address: StatementCompanyAddressSettings?
    public var contact: String?

    public init(
        name: String? = nil,
        legalForm: String? = nil,
        kvk: String? = nil,
        rsin: String? = nil,
        btw: String? = nil,
        address: StatementCompanyAddressSettings? = nil,
        contact: String? = nil
    ) {
        self.name = name
        self.legalForm = legalForm
        self.kvk = kvk
        self.rsin = rsin
        self.btw = btw
        self.address = address
        self.contact = contact
    }
}

public struct StatementCompanyAddressSettings: Codable, Sendable {
    public var street: String?
    public var number: String?
    public var areaCode: String?
    public var city: String?

    public init(
        street: String? = nil,
        number: String? = nil,
        areaCode: String? = nil,
        city: String? = nil
    ) {
        self.street = street
        self.number = number
        self.areaCode = areaCode
        self.city = city
    }
}

public struct StatementEquitySettings: Codable, Sendable {
    public var preset: String?
    public var views: [StatementEquityViewSettings]
    public var profitSplit: ProfitSplitRule?

    public init(
        preset: String? = nil,
        views: [StatementEquityViewSettings] = [],
        profitSplit: ProfitSplitRule? = nil
    ) {
        self.preset = preset
        self.views = views
        self.profitSplit = profitSplit
    }
}

public struct StatementEquityViewSettings: Codable, Sendable {
    public var alias: String
    public var sections: [StatementEquitySectionSettings]

    public init(
        alias: String,
        sections: [StatementEquitySectionSettings]
    ) {
        self.alias = alias
        self.sections = sections
    }
}

public struct StatementEquitySectionSettings: Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case rows
        case standard
    }

    public var kind: Kind
    public var rows: [StatementEquityRowSettings]

    public init(
        kind: Kind = .rows,
        rows: [StatementEquityRowSettings] = []
    ) {
        self.kind = kind
        self.rows = rows
    }
}

public struct StatementEquityRowSettings: Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case owner
        case split
        case subtotal
    }

    public var kind: Kind
    public var owner: StatementEntityPath?
    public var share: Percentage?
    public var label: String?
    public var includeInSum: Bool?
    public var members: [StatementEquityMemberSettings]

    public init(
        kind: Kind,
        owner: StatementEntityPath? = nil,
        share: Percentage? = nil,
        label: String? = nil,
        includeInSum: Bool? = nil,
        members: [StatementEquityMemberSettings] = []
    ) {
        self.kind = kind
        self.owner = owner
        self.share = share
        self.label = label
        self.includeInSum = includeInSum
        self.members = members
    }
}

public struct StatementEquityMemberSettings: Codable, Sendable {
    public var owner: StatementEntityPath
    public var share: Percentage

    public init(
        owner: StatementEntityPath,
        share: Percentage
    ) {
        self.owner = owner
        self.share = share
    }
}

public struct StatementEntityPath: Codable, Sendable, Hashable {
    public var segments: [String]

    public init(
        segments: [String]
    ) {
        self.segments = segments
    }
}

/// What `ec` reports about books that compile, from `checks { … }` in the settings.
public struct CheckSettings: Codable, Sendable, Equatable {
    public enum Level: String, Codable, Sendable, CaseIterable {
        case allow
        case warning
        case error
    }

    /// A line of 0 changes nothing; this says whether `ec` mentions it.
    public var zeroAmounts: Level
    /// Every warning stops the command, as an error does. `--warnings-as-errors` does the same once.
    public var warningsAsErrors: Bool

    public init(
        zeroAmounts: Level = .allow,
        warningsAsErrors: Bool = false
    ) {
        self.zeroAmounts = zeroAmounts
        self.warningsAsErrors = warningsAsErrors
    }
}
