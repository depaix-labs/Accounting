import Foundation
import Position

public struct DepreciationConfigDraft: Sendable, Codable {

    public var residual: DepreciationResidual
    public var accountRef: AccountRef
    public var contraRef: AccountRef

    public var method: DepreciationMethod
    public var usefulLifeYears: Decimal

    public init(
        residual: DepreciationResidual,
        accountRef: AccountRef,
        contraRef: AccountRef,
        method: DepreciationMethod,
        usefulLifeYears: Decimal
    ) {
        self.residual = residual
        self.accountRef = accountRef
        self.contraRef = contraRef
        self.method = method
        self.usefulLifeYears = usefulLifeYears
    }

    public func resolve(
        for key: EntityKey,
        entity: EntityDef,
        accounts: AccountStore,
        at loc: Position? = nil
    ) throws -> DepreciationConfig {
        let expenseNode = try accounts.resolve(accountRef, at: loc)
        let expense = try AccountKey(expenseNode.codes.code)

        let contraNode = try accounts.resolve(contraRef, at: loc)
        let contra = try AccountKey(contraNode.codes.code)

        let profile = try DepreciationProfileAccess.resolve(
            for: key,
            entity: entity,
        )

        let resolvedSchedule = DepreciationScheduleSetting(
            method: method,
            usefulLifeYears: usefulLifeYears,
            effectiveDate: profile.commissionDate
        )

        return DepreciationConfig(
            schedule: resolvedSchedule,
            acquistion: profile.acquisition,
            residual: residual,
            account: expense,
            contra: contra
        )
    }
}
