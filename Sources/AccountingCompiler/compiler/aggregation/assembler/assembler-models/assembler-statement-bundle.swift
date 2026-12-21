import Accounting
import Foundation

public struct StatementBundle: Sendable, PresentableOutput {
    public let balance: [StatementLine]
    public let income: [StatementLine]
    public let totalsById: [Int: Decimal]
    public let entity: EntityBreakdown?
    public let analytics: BundleAnalytics?
    public let autoCloseAudit: AutoCloseAudit?
    /// The period's profit per owner, when the bundle was assembled from dated entries.
    public let profitSplit: ProfitSplit?

    public init(
        balance: [StatementLine],
        income: [StatementLine],
        totalsById: [Int: Decimal],
        entity: EntityBreakdown? = nil,
        analytics: BundleAnalytics? = nil,
        autoCloseAudit: AutoCloseAudit? = nil,
        profitSplit: ProfitSplit? = nil
    ) {
        self.balance = balance
        self.income = income
        self.totalsById = totalsById
        self.entity = entity
        self.analytics = analytics
        self.autoCloseAudit = autoCloseAudit
        self.profitSplit = profitSplit
    }
}

extension StatementBundle {
    public func withAnalytics(
        _ analytics: BundleAnalytics?
    ) -> StatementBundle {
        .init(
            balance: balance,
            income: income,
            totalsById: totalsById,
            entity: entity,
            analytics: analytics,
            autoCloseAudit: autoCloseAudit,
            profitSplit: profitSplit
        )
    }

    public func withAutoCloseAudit(
        _ audit: AutoCloseAudit?
    ) -> StatementBundle {
        .init(
            balance: balance,
            income: income,
            totalsById: totalsById,
            entity: entity,
            analytics: analytics,
            autoCloseAudit: audit,
            profitSplit: profitSplit
        )
    }

    public func withProfitSplit(
        _ split: ProfitSplit?
    ) -> StatementBundle {
        .init(
            balance: balance,
            income: income,
            totalsById: totalsById,
            entity: entity,
            analytics: analytics,
            autoCloseAudit: autoCloseAudit,
            profitSplit: split
        )
    }
}
