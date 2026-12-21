import Foundation
import Primitives

/// Diagnostic evidence for Accounting-owned rules. No accounting semantics leak into Primitives.
public enum AccountingInvarianceReason: InvarianceReason {
    case entry_unbalanced(debit: Decimal, credit: Decimal, delta: Decimal)
    case entry_empty
    case entry_posting_date_unresolved
    case transaction_reference_missing(Int)
    case account_reference_missing(AccountKey)
    case entity_reference_missing(EntityKey)

    public var code: InvarianceCode {
        switch self {
        case .entry_unbalanced: .custom("accounting.entry.unbalanced")
        case .entry_empty: .custom("accounting.entry.empty")
        case .entry_posting_date_unresolved: .custom("accounting.entry.posting_date_unresolved")
        case .transaction_reference_missing: .custom("accounting.transaction.reference_missing")
        case .account_reference_missing: .custom("accounting.account.reference_missing")
        case .entity_reference_missing: .custom("accounting.entity.reference_missing")
        }
    }

    public var message: String {
        switch self {
        case .entry_unbalanced(_, _, let delta): "Entry imbalance: \(delta)."
        case .entry_empty: "Entry must contain posting lines."
        case .entry_posting_date_unresolved: "Posting date is not absolute."
        case .transaction_reference_missing(let id): "Unknown transaction reference: \(id)."
        case .account_reference_missing(let key): "Unknown account: \(key.code)."
        case .entity_reference_missing: "Unknown entity reference."
        }
    }
}

public struct AccountingEntryInvarianceRules: Sendable {
    public init() {}

    public var nonempty: InvarianceRule<ResolvedEntry> {
        InvarianceRule { entry in
            entry.lines.isEmpty ? [
                InvarianceViolation(
                    AccountingInvarianceReason.entry_empty,
                    path: [.field("lines")]
                )
            ] : []
        }
    }

    public var balanced: InvarianceRule<ResolvedEntry> {
        InvarianceRule { entry in
            var debit: Decimal = 0
            var credit: Decimal = 0
            for line in entry.lines {
                if line.direction == .debit {
                    debit += line.amount.value
                } else {
                    credit += line.amount.value
                }
            }
            guard !debit.isNaN && !credit.isNaN else {
                return [
                    InvarianceViolation(
                        InvarianceNonfiniteNumber(actual: debit - credit),
                        path: [.field("lines")]
                    )
                ]
            }
            guard debit != credit else { return [] }
            return [
                InvarianceViolation(
                    AccountingInvarianceReason.entry_unbalanced(
                        debit: debit,
                        credit: credit,
                        delta: debit - credit
                    ),
                    path: [.field("lines")]
                )
            ]
        }
    }

    public var posting_date_resolved: InvarianceRule<ResolvedEntry> {
        InvarianceRule { entry in
            guard case .absolute = entry.date else {
                return [
                    InvarianceViolation(
                        AccountingInvarianceReason.entry_posting_date_unresolved,
                        path: [.field("date")]
                    )
                ]
            }

            return []
        }
    }
}

public extension InvarianceRule where Value == ResolvedEntry {
    static var entry: AccountingEntryInvarianceRules { .init() }
}

public struct AccountingReferenceInvarianceRules: Sendable {
    public init() {}

    public func resolved(in store: TransactionStore) -> InvarianceRule<[TransactionKey]> {
        InvarianceRule { keys in
            keys.enumerated().compactMap { index, key in
                store.byID[key] == nil ? InvarianceViolation(
                    AccountingInvarianceReason.transaction_reference_missing(key.id),
                    path: [.index(index)]
                ) : nil
            }
        }
    }
}

public extension InvarianceRule where Value == [TransactionKey] {
    static var references: AccountingReferenceInvarianceRules { .init() }
}

public struct AccountingAccountReferenceInvarianceRules: Sendable {
    public init() {}

    public func exists(
        where contains: @escaping @Sendable (AccountKey) -> Bool
    ) -> InvarianceRule<ResolvedLine> {
        InvarianceRule { line in
            contains(line.account) ? [] : [
                InvarianceViolation(
                    AccountingInvarianceReason.account_reference_missing(line.account),
                    path: [.field("account")]
                )
            ]
        }
    }
}

public extension InvarianceRule where Value == ResolvedLine {
    static var account: AccountingAccountReferenceInvarianceRules { .init() }
}

public struct AccountingEntityReferenceInvarianceRules: Sendable {
    public init() {}

    public func exists(
        where contains: @escaping @Sendable (EntityKey) -> Bool
    ) -> InvarianceRule<ResolvedLine> {
        InvarianceRule { line in
            contains(line.entity) ? [] : [
                InvarianceViolation(
                    AccountingInvarianceReason.entity_reference_missing(line.entity),
                    path: [.field("entity")]
                )
            ]
        }
    }
}

public extension InvarianceRule where Value == ResolvedLine {
    static var entity: AccountingEntityReferenceInvarianceRules { .init() }
}
