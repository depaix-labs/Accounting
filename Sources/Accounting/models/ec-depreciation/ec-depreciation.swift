import Errors
import Foundation
import Primitives

/// Everything the depreciation of an asset is calculated from.
public struct DepreciationConfig: Invariant, Sendable {
    public struct Raw: Sendable {
        public var cost: Decimal
        /// The day the asset was taken into use.
        public var start: Date
        public var life: UsefulLife
        public var residual: DepreciationResidual
        public var account: AccountKey
        public var contra: AccountKey
        /// The day the asset was sold or scrapped. That month has no depreciation any more.
        public var disposed: Date?

        public init(
            cost: Decimal,
            start: Date,
            life: UsefulLife,
            residual: DepreciationResidual = .percentage(.zero),
            account: AccountKey,
            contra: AccountKey,
            disposed: Date? = nil
        ) {
            self.cost = cost
            self.start = start
            self.life = life
            self.residual = residual
            self.account = account
            self.contra = contra
            self.disposed = disposed
        }
    }

    public enum Error: SemanticError, ErrorNamespaced, Equatable {
        case residualExceedsCost(residual: Decimal, cost: Decimal)

        public static let errorNamespace = "accounting.depreciation"

        public var errorCode: String {
            "residual_exceeds_cost"
        }

        public var errorPresentation: ErrorPresentation {
            switch self {
            case .residualExceedsCost(let residual, let cost):
                .init(message: "The residual value is \(residual), more than the cost of \(cost).")
            }
        }
    }

    public let cost: Decimal
    public let start: Date
    public let life: UsefulLife
    public let residualAmount: Decimal
    public let residualPercentage: Decimal
    public let account: AccountKey
    public let contra: AccountKey
    public let disposed: Date?

    /// What is written off in total.
    public var base: Decimal {
        cost - residualAmount
    }

    public init(_ raw: Raw) throws(Error) {
        let residual = raw.residual.amount(of: raw.cost)

        guard residual <= raw.cost else {
            throw .residualExceedsCost(residual: residual, cost: raw.cost)
        }

        self.cost = raw.cost
        self.start = raw.start
        self.life = raw.life
        self.residualAmount = residual
        self.residualPercentage = raw.residual.percentage(of: raw.cost)
        self.account = raw.account
        self.contra = raw.contra
        self.disposed = raw.disposed
    }
}

public extension EntityStore {
    func pairs() -> AnySequence<(EntityKey, EntityDef)> {
        AnySequence(self.byFull.map { ($0.key, $0.value) })
    }

    /// Links every `depreciation` block to its accounts in the chart, and to the cost and first day
    /// in the profile of its asset.
    func linkDepreciation(
        using accounts: AccountStore
    ) throws -> [EntityKey: DepreciationConfig] {
        var configs: [EntityKey: DepreciationConfig] = [:]

        for (key, entity) in byFull {
            guard let declared = entity.depreciation else {
                continue
            }

            do {
                let profile = try DepreciationProfileAccess.resolve(for: key, entity: entity)

                configs[key] = try DepreciationConfig(
                    .init(
                        cost: profile.acquisition.cost,
                        start: profile.commissionDate,
                        life: declared.life,
                        residual: declared.residual,
                        account: AccountKey(accounts.resolve(declared.account, at: nil).codes.code),
                        contra: AccountKey(accounts.resolve(declared.contra, at: nil).codes.code),
                        disposed: entity.profile?.disposal?.date
                    )
                )
            } catch {
                throw error.inContext("reading the depreciation of \(key.identifier(displaying: .fullchain))")
            }
        }

        return configs
    }
}
