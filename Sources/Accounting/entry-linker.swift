import Errors
import Foundation
import Position

/// Looks up everything an entry refers to: entities, accounts and transactions, and a date that was
/// left to the folder it is in.
public struct EntryLinker: Sendable {
    public let entities: EntityStore
    public let accounts: AccountStore
    public let transactions: TransactionStore
    public let settings: EntryCompilerSettings
    public let localAccounts: LocalAccountCatalog?

    public init(
        entities: EntityStore,
        accounts: AccountStore,
        transactions: TransactionStore,
        settings: EntryCompilerSettings,
        localAccounts: LocalAccountCatalog? = nil
    ) {
        self.entities = entities
        self.accounts = accounts
        self.transactions = transactions
        self.settings = settings
        self.localAccounts = localAccounts
    }

    public func link(
        _ entries: [Entry]
    ) throws -> [LinkedEntry] {
        // Books with an impossible depreciation aren't right, also when nothing reports it yet.
        _ = try entities.linkDepreciation(using: accounts)
        _ = try entities.linkDisposals(using: accounts)
        return try entries.map(link)
    }

    public func link(
        _ entry: Entry
    ) throws -> LinkedEntry {
        do {
            return try LinkedEntry(
                .init(
                    id: entry.id,
                    date: entry.postingDate(using: settings),
                    lines: entry.lines.map { try link($0, of: entry) },
                    details: entry.details,
                    metadata: entry.metadata,
                    transactionReferences: transactions.resolveAll(
                        ids: entry.transactionReferences,
                        at: entry.location
                    ),
                    vat: entry.vat,
                    location: entry.location,
                    mistake: entry.mistake,
                    select: entry.select,
                    verbose: entry.verbose
                )
            )
        } catch {
            throw error.inContext(
                "reading entry \(entry.id.map(String.init) ?? "without an id")\(entry.location.map { " (\($0))" } ?? "")"
            )
        }
    }

    private func link(
        _ line: Line,
        of entry: Entry
    ) throws -> LinkedLine {
        let place = line.location ?? entry.location
        let entity = try entities.resolve(line.entity, at: place)

        // Only explicit local-code references enter the local namespace.
        // Identifier/path references retain their existing RGS semantics.
        let localAccount: LocalAccount?
        if case .code(let code) = line.account,
           let localAccounts,
           let key = try? AccountKey(code) {
            localAccount = localAccounts.account(for: key)
        } else {
            localAccount = nil
        }

        let node = try accounts.resolve(
            localAccount.map { AccountRef.identifier($0.rgsIdentifier) } ?? line.account,
            at: place
        )

        if let localAccount {
            guard let catalogNode = localAccounts?.rgsNode(for: localAccount.key),
                  catalogNode.id == node.id,
                  catalogNode.codes.code == node.codes.code,
                  catalogNode.side == node.side,
                  catalogNode.direction == node.direction,
                  node.postable else {
                throw LocalAccountError.incompatibleChartBinding(
                    code: localAccount.key.code,
                    identifier: localAccount.rgsIdentifier
                )
            }
        }

        try validateEntityAccountIntersection(
            entity: entity,
            account: node,
            at: place
        )

        return LinkedLine(
            entity: entity.key,
            account: try AccountKey(node.codes.code),
            direction: line.direction,
            amount: line.amount,
            adjustment: line.adjustment,
            localAccount: localAccount?.key
        )
    }
}

// helpers for validation

private enum LiquidEntityKind {
    case balance
    case cash
}

private enum LiquidAccountKind {
    case bank
    case cash
}

@inline(__always)
private func liquidEntityKind(
    from entity: EntityDef
) -> LiquidEntityKind? {
    guard entity.key.class == "liquids" else {
        return nil
    }

    switch entity.key.family {
    case "balance":
        return .balance

    case "cash":
        return .cash

    default:
        return nil
    }
}

@inline(__always)
private func liquidAccountKind(
    from node: RGSNode
) -> LiquidAccountKind? {
    let code = node.codes.code

    if code.hasPrefix("BLimBan") {
        return .bank
    }

    if code.hasPrefix("BLimKas") {
        return .cash
    }

    return nil
}

@inline(__always)
private func validateEntityAccountIntersection(
    entity: EntityDef,
    account node: RGSNode,
    at loc: Position?
) throws {
    guard
        let entityKind = liquidEntityKind(from: entity),
        let accountKind = liquidAccountKind(from: node)
    else {
        return
    }

    switch (entityKind, accountKind) {
    case (.balance, .bank):
        return

    case (.cash, .cash):
        return

    case (.cash, .bank):
        throw EntryCompilerResolverError.incompatibleEntityAccount(
            entity: entity.key.identifier(displaying: .fullchain),
            account: node.codes.code,
            reason: "cash entities only belong on BLimKas* accounts, not BLimBan* accounts",
            at: loc
        )

    case (.balance, .cash):
        throw EntryCompilerResolverError.incompatibleEntityAccount(
            entity: entity.key.identifier(displaying: .fullchain),
            account: node.codes.code,
            reason: "balance entities only belong on BLimBan* accounts, not BLimKas* accounts",
            at: loc
        )
    }
}
