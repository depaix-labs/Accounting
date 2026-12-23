import Accounting
import Foundation

public struct AssetsOverview: PresentableOutput {
    public let period: PeriodWindow
    public let rows: [AssetsOverviewRow]
    public let groups: [AssetsOverviewGroup]
    public let summary: AssetsOverviewSummary
    public let diagnosticCounts: [String: Int]

    public init(
        period: PeriodWindow,
        rows: [AssetsOverviewRow],
        groups: [AssetsOverviewGroup],
        summary: AssetsOverviewSummary,
        diagnosticCounts: [String: Int]
    ) {
        self.period = period
        self.rows = rows
        self.groups = groups
        self.summary = summary
        self.diagnosticCounts = diagnosticCounts
    }
}

public struct AssetsOverviewOwnerShareAmounts: Sendable {
    public let ownerLabel: String
    public let openingCarryingAmount: Decimal
    public let periodInvestment: Decimal
    public let closingCarryingAmount: Decimal

    public init(
        ownerLabel: String,
        openingCarryingAmount: Decimal,
        periodInvestment: Decimal,
        closingCarryingAmount: Decimal
    ) {
        self.ownerLabel = ownerLabel
        self.openingCarryingAmount = openingCarryingAmount
        self.periodInvestment = periodInvestment
        self.closingCarryingAmount = closingCarryingAmount
    }
}

public struct AssetsOverviewAmounts: Sendable {
    public let acquisitionCost: Decimal
    public let openingCarryingAmount: Decimal
    public let periodInvestment: Decimal
    public let periodDepreciation: Decimal
    public let closingCarryingAmount: Decimal
    public let residualAmount: Decimal

    public let shareBreakdown: [AssetsOverviewOwnerShareAmounts]

    public var shareOpeningCarryingAmount: Decimal {
        shareBreakdown.reduce(0) { $0 + $1.openingCarryingAmount }
    }

    public var sharePeriodInvestment: Decimal {
        shareBreakdown.reduce(0) { $0 + $1.periodInvestment }
    }

    public var shareClosingCarryingAmount: Decimal {
        shareBreakdown.reduce(0) { $0 + $1.closingCarryingAmount }
    }

    public init(
        acquisitionCost: Decimal,
        openingCarryingAmount: Decimal,
        periodInvestment: Decimal,
        periodDepreciation: Decimal,
        closingCarryingAmount: Decimal,
        residualAmount: Decimal,
        shareBreakdown: [AssetsOverviewOwnerShareAmounts] = []
    ) {
        self.acquisitionCost = acquisitionCost
        self.openingCarryingAmount = openingCarryingAmount
        self.periodInvestment = periodInvestment
        self.periodDepreciation = periodDepreciation
        self.closingCarryingAmount = closingCarryingAmount
        self.residualAmount = residualAmount
        self.shareBreakdown = shareBreakdown
    }
}

public struct AssetsOverviewLine: Sendable {
    public let category: AssetsOverviewCategory
    public let name: String
    public let rows: [AssetsOverviewRow]
    public let flaggedAssetCount: Int
    public let totals: AssetsOverviewAmounts

    public init(
        category: AssetsOverviewCategory,
        name: String,
        rows: [AssetsOverviewRow],
        flaggedAssetCount: Int,
        totals: AssetsOverviewAmounts
    ) {
        self.category = category
        self.name = name
        self.rows = rows
        self.flaggedAssetCount = flaggedAssetCount
        self.totals = totals
    }
}

public struct AssetsOverviewSummary: Sendable {
    public let assetCount: Int
    public let flaggedAssetCount: Int
    public let totals: AssetsOverviewAmounts

    public let unclassifiedNonZeroAssetCount: Int
    public let unclassifiedNonZeroTotals: AssetsOverviewAmounts
    public let unclassifiedNonZeroRows: [AssetsOverviewRow]

    public init(
        assetCount: Int,
        flaggedAssetCount: Int,
        totals: AssetsOverviewAmounts,
        unclassifiedNonZeroAssetCount: Int,
        unclassifiedNonZeroTotals: AssetsOverviewAmounts,
        unclassifiedNonZeroRows: [AssetsOverviewRow]
    ) {
        self.assetCount = assetCount
        self.flaggedAssetCount = flaggedAssetCount
        self.totals = totals
        self.unclassifiedNonZeroAssetCount = unclassifiedNonZeroAssetCount
        self.unclassifiedNonZeroTotals = unclassifiedNonZeroTotals
        self.unclassifiedNonZeroRows = unclassifiedNonZeroRows
    }
}

public struct AssetsOverviewGroup: Sendable {
    public let section: AssetsOverviewSection
    public let name: String
    public let totalLabel: String
    public let lines: [AssetsOverviewLine]
    public let flaggedAssetCount: Int
    public let totals: AssetsOverviewAmounts

    public init(
        section: AssetsOverviewSection,
        name: String,
        totalLabel: String,
        lines: [AssetsOverviewLine],
        flaggedAssetCount: Int,
        totals: AssetsOverviewAmounts
    ) {
        self.section = section
        self.name = name
        self.totalLabel = totalLabel
        self.lines = lines
        self.flaggedAssetCount = flaggedAssetCount
        self.totals = totals
    }
}

public enum AssetsOverviewIssueSeverity: Int, Sendable, Codable, Comparable, CaseIterable {
    case info = 0
    case warning = 1
    case error = 2

    public static func < (
        lhs: AssetsOverviewIssueSeverity,
        rhs: AssetsOverviewIssueSeverity
    ) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct AssetsOverviewIssue: Sendable, Codable, Hashable {
    public let severity: AssetsOverviewIssueSeverity
    public let message: String

    public init(
        severity: AssetsOverviewIssueSeverity,
        message: String
    ) {
        self.severity = severity
        self.message = message
    }
}

public struct AssetsOverviewRenderOptions: Sendable {
    public var diagnostics: Bool
    public var showUnderlyingRows: Bool
    public var showOnlyFlaggedUnderlyingRows: Bool
    public var showZeroUnderlyingRows: Bool
    public var diagnosticsOnlyForFlaggedRows: Bool

    public init(
        diagnostics: Bool = false,
        showUnderlyingRows: Bool = true,
        showOnlyFlaggedUnderlyingRows: Bool = false,
        showZeroUnderlyingRows: Bool = false,
        diagnosticsOnlyForFlaggedRows: Bool = true
    ) {
        self.diagnostics = diagnostics
        self.showUnderlyingRows = showUnderlyingRows
        self.showOnlyFlaggedUnderlyingRows = showOnlyFlaggedUnderlyingRows
        self.showZeroUnderlyingRows = showZeroUnderlyingRows
        self.diagnosticsOnlyForFlaggedRows = diagnosticsOnlyForFlaggedRows
    }
}

public struct AssetsOverviewRow: Sendable {
    public let entityKey: EntityKey
    public let displayName: String
    public let details: String?

    public let category: AssetsOverviewCategory
    public let type: String?

    public let acquisitionDate: Date?
    public let commissionDate: Date?
    /// Set when the asset was gone by the end of the period. The cost and residual are 0 then.
    public let disposalDate: Date?

    /// What is on the balance sheet at the end of the period.
    public let acquisitionCost: Decimal?
    public let usefulLifeYears: Decimal?
    public let residualPercentage: Decimal?
    public let residualAmount: Decimal?

    public let depreciationAccountCode: String?
    public let contraAccountCode: String?

    public let openingCarryingAmount: Decimal
    public let periodInvestment: Decimal
    public let periodDepreciation: Decimal
    public let closingCarryingAmount: Decimal

    public let ownerShares: [KIAAssetShare]

    public let issues: [AssetsOverviewIssue]
    public let flags: [String]

    public init(
        entityKey: EntityKey,
        displayName: String,
        details: String?,
        category: AssetsOverviewCategory,
        type: String?,
        acquisitionDate: Date?,
        commissionDate: Date?,
        disposalDate: Date?,
        acquisitionCost: Decimal?,
        usefulLifeYears: Decimal?,
        residualPercentage: Decimal?,
        residualAmount: Decimal?,
        depreciationAccountCode: String?,
        contraAccountCode: String?,
        openingCarryingAmount: Decimal,
        periodInvestment: Decimal,
        periodDepreciation: Decimal,
        closingCarryingAmount: Decimal,
        ownerShares: [KIAAssetShare],
        issues: [AssetsOverviewIssue]
    ) {
        self.entityKey = entityKey
        self.displayName = displayName
        self.details = details
        self.category = category
        self.type = type
        self.acquisitionDate = acquisitionDate
        self.commissionDate = commissionDate
        self.disposalDate = disposalDate
        self.acquisitionCost = acquisitionCost
        self.usefulLifeYears = usefulLifeYears
        self.residualPercentage = residualPercentage
        self.residualAmount = residualAmount
        self.depreciationAccountCode = depreciationAccountCode
        self.contraAccountCode = contraAccountCode
        self.openingCarryingAmount = openingCarryingAmount
        self.periodInvestment = periodInvestment
        self.periodDepreciation = periodDepreciation
        self.closingCarryingAmount = closingCarryingAmount
        self.ownerShares = ownerShares
        self.issues = issues
        self.flags = issues.map(\.message)
    }

    public var highestIssueSeverity: AssetsOverviewIssueSeverity? {
        issues.map(\.severity).max()
    }

    public var hasIssues: Bool {
        !issues.isEmpty
    }

    public var hasErrorIssues: Bool {
        issues.contains { $0.severity == .error }
    }

    public var hasWarningOrHigherIssues: Bool {
        issues.contains { $0.severity >= .warning }
    }
}
