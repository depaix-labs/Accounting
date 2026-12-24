import Foundation
import Position

public enum IssueKind: String, Codable, Sendable, CaseIterable {
    /// Two sources disagree.
    case discrepancy
    /// Something to find out or to decide.
    case question
    /// A receipt, an invoice or an entry that should exist, but doesn't.
    case missing
}

/// An `issue` in `issues/`, as written: what is wrong with the books, unclear or still to be checked.
public struct Issue: Sendable, Codable {
    public let id: Int
    public let date: Date
    public let kind: IssueKind
    public let details: String
    public let entries: [Int]
    public let transactions: [Int]
    public let entities: [EntityRef]
    /// The changes it is about, not the ones that resolve it.
    public let changes: [Int]
    /// Only a discrepancy has them.
    public let checks: [FigureCheck]
    public let location: Position?

    public init(
        id: Int,
        date: Date,
        kind: IssueKind,
        details: String,
        entries: [Int] = [],
        transactions: [Int] = [],
        entities: [EntityRef] = [],
        changes: [Int] = [],
        checks: [FigureCheck] = [],
        location: Position? = nil
    ) {
        self.id = id
        self.date = date
        self.kind = kind
        self.details = details
        self.entries = entries
        self.transactions = transactions
        self.entities = entities
        self.changes = changes
        self.checks = checks
        self.location = location
    }
}

/// An issue of which every reference exists.
public struct LinkedIssue: Sendable {
    public let id: Int
    public let date: Date
    public let kind: IssueKind
    public let details: String
    public let entries: [Int]
    public let transactions: [TransactionKey]
    public let entities: [EntityKey]
    public let changes: [Int]
    /// Only a discrepancy has them.
    public let checks: [LinkedFigureCheck]
    /// The changes that resolve it. There is no written state.
    public let resolvedBy: [Int]
    public let location: Position?

    public var isOpen: Bool {
        resolvedBy.isEmpty
    }
}
