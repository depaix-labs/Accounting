import Foundation
import Position

public enum ChangeKind: String, Codable, Sendable, CaseIterable {
    /// A rule or a choice, for what comes after it.
    case decision
    /// The books were changed.
    case correction
    /// Two sources disagree. It is open until another change resolves it.
    case discrepancy
}

/// A `change` in `changes/`, as written: why something in the books is the way it is.
public struct Change: Sendable, Codable {
    public let id: Int
    public let date: Date
    public let kind: ChangeKind
    public let details: String
    public let entries: [Int]
    public let transactions: [Int]
    public let entities: [EntityRef]
    /// The decisions this is based on.
    public let follows: [Int]
    /// The discrepancies this puts an end to.
    public let resolves: [Int]
    public let location: Position?

    public init(
        id: Int,
        date: Date,
        kind: ChangeKind,
        details: String,
        entries: [Int] = [],
        transactions: [Int] = [],
        entities: [EntityRef] = [],
        follows: [Int] = [],
        resolves: [Int] = [],
        location: Position? = nil
    ) {
        self.id = id
        self.date = date
        self.kind = kind
        self.details = details
        self.entries = entries
        self.transactions = transactions
        self.entities = entities
        self.follows = follows
        self.resolves = resolves
        self.location = location
    }
}

/// A change of which every reference exists.
public struct LinkedChange: Sendable {
    public let id: Int
    public let date: Date
    public let kind: ChangeKind
    public let details: String
    public let entries: [Int]
    public let transactions: [TransactionKey]
    public let entities: [EntityKey]
    public let follows: [Int]
    public let resolves: [Int]
    /// The changes that resolve this one. Only a discrepancy has them.
    public let resolvedBy: [Int]
    public let location: Position?

    public var isOpen: Bool {
        kind == .discrepancy && resolvedBy.isEmpty
    }
}
