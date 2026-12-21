import Foundation
import Position

public struct ResolvedLine: Hashable, Codable, Sendable {
    public let entity: EntityKey
    /// RGS classification key used by existing statements, VAT, and trial balances.
    public let account: AccountKey
    /// Distinct project-local posting identity, when the source was resolved through a local catalog.
    public let localAccount: AccountKey?
    public let direction: Direction
    public let amount: Money
    public let adjustment: InventoryAdjustment?

    public let location: Position?
    
    public init(
        entity: EntityKey,
        account: AccountKey,
        direction: Direction,
        amount: Money,
        adjustment: InventoryAdjustment?,
        localAccount: AccountKey? = nil,

        location: Position? = nil
    ) {
        self.entity = entity
        self.account = account
        self.localAccount = localAccount
        self.direction = direction
        self.amount = amount
        self.adjustment = adjustment

        self.location = location
    }
}

public struct ResolvedEntry: Hashable, Codable, Sendable {
    public var id: Int?
    public var date: DateSpecification
    public var lines: [ResolvedLine]
    public var details: String?
    public var timezone: String?
    public var metadata: [String: String]
    public var transactionReferences: [TransactionKey]
    public var vat: VATAnnotation?

    public var location: Position?
    public var mistake: Mistake?
    public var select: EntrySelect?
    public var verbose: Bool

    
    public init(
        id: Int?,
        date: DateSpecification,
        lines: [ResolvedLine],
        details: String?,
        timezone: String?,
        metadata: [String: String],
        transactionReferences: [TransactionKey],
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
        self.timezone = timezone
        self.metadata = metadata
        self.transactionReferences = transactionReferences
        self.vat = vat

        self.location = location
        self.mistake = mistake
        self.select = select
        self.verbose = verbose
    }

    @inlinable
    public func assertBalancing() throws {
        var sum: Decimal = 0
        for l in lines {
            sum += (l.direction == .debit ? +l.amount.value : -l.amount.value)
        }
        if sum != 0 {
            throw CompilingAssertionError.unbalanced(id: id, delta: sum)
        }
    }
}
