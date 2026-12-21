import Errors
import Foundation
import Position
import Primitives

/// A line whose entity and account exist.
public struct LinkedLine: Hashable, Codable, Sendable {
    public let entity: EntityKey
    /// RGS classification key used by existing statements, VAT, and trial balances.
    public let account: AccountKey
    /// Distinct project-local posting identity, when the source was linked through a local catalog.
    public let localAccount: AccountKey?
    public let direction: Direction
    public let amount: Money
    public let adjustment: InventoryAdjustment?

    /// The amount as the ledger adds it up: debit is positive, credit negative.
    public var signedAmount: Decimal {
        direction == .debit ? amount.value : -amount.value
    }

    public init(
        entity: EntityKey,
        account: AccountKey,
        direction: Direction,
        amount: Money,
        adjustment: InventoryAdjustment? = nil,
        localAccount: AccountKey? = nil
    ) {
        self.entity = entity
        self.account = account
        self.localAccount = localAccount
        self.direction = direction
        self.amount = amount
        self.adjustment = adjustment
    }
}

/// An entry that can be counted: it has a date, everything it refers to exists, and debit equals
/// credit. `EntryLinker` makes them from the entries as they were written.
public struct LinkedEntry: Invariant, Hashable, Sendable {
    public struct Raw: Hashable, Sendable {
        public var id: Int?
        public var date: Date
        public var lines: [LinkedLine]
        public var details: String?
        public var metadata: [String: String]
        public var transactionReferences: [TransactionKey]
        public var vat: VATAnnotation?
        public var location: Position?
        public var mistake: Mistake?
        public var select: EntrySelect?
        public var verbose: Bool

        public init(
            id: Int?,
            date: Date,
            lines: [LinkedLine],
            details: String? = nil,
            metadata: [String: String] = [:],
            transactionReferences: [TransactionKey] = [],
            vat: VATAnnotation? = nil,
            location: Position? = nil,
            mistake: Mistake? = nil,
            select: EntrySelect? = nil,
            verbose: Bool = false
        ) {
            self.id = id
            self.date = date
            self.lines = lines
            self.details = details
            self.metadata = metadata
            self.transactionReferences = transactionReferences
            self.vat = vat
            self.location = location
            self.mistake = mistake
            self.select = select
            self.verbose = verbose
        }
    }

    public enum Error: SemanticError, ErrorNamespaced, Equatable {
        case unbalanced(debit: Decimal, credit: Decimal)

        public static let errorNamespace = "accounting.entry"

        public var errorCode: String {
            "unbalanced"
        }

        public var errorPresentation: ErrorPresentation {
            switch self {
            case .unbalanced(let debit, let credit):
                .init(
                    message: "The entry isn't balanced: debit \(debit), credit \(credit), a difference of \((debit - credit).magnitude)."
                )
            }
        }
    }

    public let id: Int?
    public let date: Date
    public let lines: [LinkedLine]
    public let details: String?
    public let metadata: [String: String]
    public let transactionReferences: [TransactionKey]
    public let vat: VATAnnotation?
    public let location: Position?
    public let mistake: Mistake?
    public let select: EntrySelect?
    public let verbose: Bool

    public init(_ raw: Raw) throws(Error) {
        var debit = Decimal(0)
        var credit = Decimal(0)

        for line in raw.lines {
            if line.direction == .debit {
                debit += line.amount.value
            } else {
                credit += line.amount.value
            }
        }

        guard debit == credit else {
            throw .unbalanced(debit: debit, credit: credit)
        }

        self.id = raw.id
        self.date = raw.date
        self.lines = raw.lines
        self.details = raw.details
        self.metadata = raw.metadata
        self.transactionReferences = raw.transactionReferences
        self.vat = raw.vat
        self.location = raw.location
        self.mistake = raw.mistake
        self.select = raw.select
        self.verbose = raw.verbose
    }
}
