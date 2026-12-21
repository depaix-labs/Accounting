import Foundation

public enum DepreciationResolutionError: LocalizedError {
    case bothDraftAndFinal(EntityKey)
    case missingAccountRef(EntityKey)

    public var errorDescription: String? {
        switch self {
        case .bothDraftAndFinal(let k):
            return "Entity \(k.identifier(displaying: .fullchain)) has both a resolved depreciation config and a draft. Remove one."
        case .missingAccountRef(let k):
            return "Entity \(k.identifier(displaying: .fullchain)) depreciation block is missing `account`."
        }
    }
}

public enum DepreciationResolutionPass {
    public static func run(
        on entities: EntityStore,
        using accounts: AccountStore
    ) throws -> EntityStore {
        var newMap = entities.byFull

        for (key, var def) in newMap {
            let hasFinal = (def.depreciation != nil)
            let hasDraft = (def.depreciationDraft != nil)

            if hasFinal && hasDraft {
                throw DepreciationResolutionError.bothDraftAndFinal(key)
            }

            if let draft = def.depreciationDraft {
                let cfg = try draft.resolve(
                    for: key,
                    entity: def,
                    accounts: accounts,
                    at: nil
                )

                try cfg.validate()

                def.depreciation = cfg
                def.depreciationDraft = nil
                newMap[key] = def
            } else if let cfg = def.depreciation {
                try cfg.validate()
                newMap[key] = def
            }
        }

        return EntityStore(newMap)
    }
}
