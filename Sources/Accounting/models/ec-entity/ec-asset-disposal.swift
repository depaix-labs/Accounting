import Errors
import Foundation

/// The `disposal` block in the profile of an asset, as written: when it was sold or scrapped, and the
/// entry that books it. The price is only in that entry.
public struct AssetDisposalProfile: Sendable, Codable {
    public let date: Date
    public let entry: Int
    /// Takes the cost off the balance sheet: `BMvaBeiVvpDes`.
    public let account: AccountRef
    /// Takes the accumulated depreciation off the balance sheet: `BMvaBeiCaeDca`.
    public let contra: AccountRef
    /// The gain or loss: `WAfsRvmBei`.
    public let result: AccountRef

    public init(
        date: Date,
        entry: Int,
        account: AccountRef,
        contra: AccountRef,
        result: AccountRef
    ) {
        self.date = date
        self.entry = entry
        self.account = account
        self.contra = contra
        self.result = result
    }
}

/// A disposal with its accounts found in the chart.
public struct AssetDisposal: Sendable {
    public let date: Date
    public let entry: Int
    public let account: AccountKey
    public let contra: AccountKey
    public let result: AccountKey
}

public enum AssetDisposalError: LocalizedError, Sendable, Equatable {
    case beforeUse(EntityKey)

    public var errorDescription: String? {
        switch self {
        case .beforeUse(let key):
            "The disposal of '\(key.identifier(displaying: .fullchain))' is before it was acquired or taken into use."
        }
    }
}

public extension EntityStore {
    /// Links every `disposal` block to its accounts in the chart.
    func linkDisposals(
        using accounts: AccountStore
    ) throws -> [EntityKey: AssetDisposal] {
        var disposals: [EntityKey: AssetDisposal] = [:]

        for (key, entity) in byFull {
            guard let profile = entity.profile,
                  let declared = profile.disposal else {
                continue
            }

            do {
                for start in [profile.acquisitionDate, profile.commissionDate] {
                    if let start, declared.date < start {
                        throw AssetDisposalError.beforeUse(key)
                    }
                }

                disposals[key] = try AssetDisposal(
                    date: declared.date,
                    entry: declared.entry,
                    account: AccountKey(accounts.resolve(declared.account, at: nil).codes.code),
                    contra: AccountKey(accounts.resolve(declared.contra, at: nil).codes.code),
                    result: AccountKey(accounts.resolve(declared.result, at: nil).codes.code)
                )
            } catch {
                throw error.inContext("reading the disposal of \(key.identifier(displaying: .fullchain))")
            }
        }

        return disposals
    }
}
