import Accounting
import Foundation

public struct DepreciationAuditRunner {
    public struct Options: Sendable {
        public var granularity: DepreciationGranularity = .monthly
        public var tolerance: Decimal = 0.01
        public var tolerateAggregateIntraQuarter: Bool = true
        public var calendar: Calendar

        public init(
            granularity: DepreciationGranularity = .monthly,
            tolerance: Decimal = 0.01,
            tolerateAggregateIntraQuarter: Bool = true,
            calendar: Calendar
        ) {
            self.granularity = granularity
            self.tolerance = tolerance
            self.tolerateAggregateIntraQuarter = tolerateAggregateIntraQuarter
            self.calendar = calendar
        }
    }

    /// Low-level: you already have compiled stores + resolved entries.
    /// Runs: resolve entity dep configs → project → audit.
    public static func run(
        entities: EntityStore,
        accounts: AccountStore,
        linkedEntries: [LinkedEntry],
        through auditEnd: Date? = nil,
        options: Options
    ) throws -> DepreciationAuditReport {
        let configs = try entities.linkDepreciation(using: accounts)

        let end = try auditEnd ?? DepreciationAuditHorizon.endOfMonth(using: linkedEntries, calendar: options.calendar)

        let projections = configs.mapValues {
            $0.project(
                through: end,
                granularity: options.granularity,
                calendar: options.calendar
            )
        }

        let report = linkedEntries.auditDepreciation(
            projections: projections,
            configs: configs,
            granularity: options.granularity,
            calendar: options.calendar,
            tolerance: options.tolerance,
            tolerateAggregateIntraQuarter: options.tolerateAggregateIntraQuarter,
            horizonEnd: end
        )
        return report
    }
}

public extension DepreciationAuditRunner {
    static func run(
        projectRoot: URL,
        setting: CompileDriveSetting = .init(),
        verbose: Bool = false,
        through auditEnd: Date? = nil,
        options: Options
    ) throws -> DepreciationAuditReport {
        let result = try EntryCompileDriver.compile(
            projectRoot: projectRoot,
            setting: setting,
            verbose: verbose
        )
        return try Self.run(
            entities: result.entities,
            accounts: result.accounts,
            linkedEntries: result.linked,
            through: auditEnd,
            options: options
        )
    }
}
