import Errors
import Foundation
import Position

public enum RecordError: SemanticError, ErrorNamespaced, Equatable, Sendable {
    public enum Record: String, Equatable, Sendable {
        case change
        case issue
    }

    case duplicateID(Record, Int, at: Position?)
    case unknown(Record, Int, at: Position?)
    case unknownEntry(Int, at: Position?)
    case notADecision(Int, at: Position?)
    case notAnOwner(String, at: Position?)
    case refersToLater(Record, Int, at: Position?)

    public static let errorNamespace = "accounting.records"

    public var errorCode: String {
        switch self {
        case .duplicateID: "duplicate"
        case .unknown: "unknown"
        case .unknownEntry: "unknown_entry"
        case .notADecision: "not_a_decision"
        case .notAnOwner: "not_an_owner"
        case .refersToLater: "refers_to_later"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .duplicateID(let record, let id, let location):
            .init(
                message: "The \(record.rawValue) \(id) is defined twice.",
                reason: location.place,
                recoverySuggestion: "Give one of them another id."
            )

        case .unknown(let record, let id, let location):
            .init(message: "There is no \(record.rawValue) \(id).", reason: location.place)

        case .unknownEntry(let id, let location):
            .init(message: "There is no entry \(id).", reason: location.place)

        case .notADecision(let id, let location):
            .init(message: "A change follows decisions, and \(id) isn't one.", reason: location.place)

        case .notAnOwner(let name, let location):
            .init(message: "\(name) has no share in the business.", reason: location.place)

        case .refersToLater(let record, let id, let location):
            .init(message: "It refers to the \(record.rawValue) \(id), which is later or the record itself.", reason: location.place)
        }
    }
}

/// Looks up everything changes and issues refer to, so a record can't outlive what it is about.
public struct RecordLinker: Sendable {
    public let entities: EntityStore
    public let transactions: TransactionStore
    private let entries: Set<Int>

    public init(
        entities: EntityStore,
        transactions: TransactionStore,
        entries: [Entry]
    ) {
        self.entities = entities
        self.transactions = transactions
        self.entries = Set(entries.compactMap(\.id))
    }

    /// Both sorted by date, then id.
    public func link(
        changes: [Change],
        issues: [Issue]
    ) throws -> (changes: [LinkedChange], issues: [LinkedIssue]) {
        var knownChanges: [Int: Change] = [:]
        for change in changes where knownChanges.updateValue(change, forKey: change.id) != nil {
            throw RecordError.duplicateID(.change, change.id, at: change.location)
        }

        var knownIssues: [Int: Issue] = [:]
        for issue in issues where knownIssues.updateValue(issue, forKey: issue.id) != nil {
            throw RecordError.duplicateID(.issue, issue.id, at: issue.location)
        }

        var resolvedBy: [Int: Set<Int>] = [:]
        for change in changes {
            for id in change.resolves {
                resolvedBy[id, default: []].insert(change.id)
            }
        }

        let linkedChanges = try changes
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
            .map { change in
                do {
                    return try link(change, changes: knownChanges, issues: knownIssues)
                } catch {
                    throw error.inContext("reading change \(change.id)")
                }
            }

        let linkedIssues = try issues
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
            .map { issue in
                do {
                    return try link(issue, changes: knownChanges, resolvedBy: resolvedBy[issue.id] ?? [])
                } catch {
                    throw error.inContext("reading issue \(issue.id)")
                }
            }

        return (linkedChanges, linkedIssues)
    }

    private func link(
        _ change: Change,
        changes: [Int: Change],
        issues: [Int: Issue]
    ) throws -> LinkedChange {
        try checkEntries(change.entries, at: change.location)

        for id in change.follows {
            guard let decision = changes[id] else {
                throw RecordError.unknown(.change, id, at: change.location)
            }
            guard decision.id != change.id, decision.date <= change.date else {
                throw RecordError.refersToLater(.change, id, at: change.location)
            }
            guard decision.kind == .decision else {
                throw RecordError.notADecision(id, at: change.location)
            }
        }

        for id in change.resolves {
            guard let issue = issues[id] else {
                throw RecordError.unknown(.issue, id, at: change.location)
            }
            guard issue.date <= change.date else {
                throw RecordError.refersToLater(.issue, id, at: change.location)
            }
        }

        return LinkedChange(
            id: change.id,
            date: change.date,
            kind: change.kind,
            details: change.details,
            entries: change.entries,
            transactions: try transactions.resolveAll(ids: change.transactions, at: change.location),
            entities: try change.entities.map { try entities.resolve($0, at: change.location).key },
            follows: change.follows,
            resolves: change.resolves,
            location: change.location
        )
    }

    private func link(
        _ issue: Issue,
        changes: [Int: Change],
        resolvedBy: Set<Int>
    ) throws -> LinkedIssue {
        try checkEntries(issue.entries, at: issue.location)

        for id in issue.changes where changes[id] == nil {
            throw RecordError.unknown(.change, id, at: issue.location)
        }

        return LinkedIssue(
            id: issue.id,
            date: issue.date,
            kind: issue.kind,
            details: issue.details,
            entries: issue.entries,
            transactions: try transactions.resolveAll(ids: issue.transactions, at: issue.location),
            entities: try issue.entities.map { try entities.resolve($0, at: issue.location).key },
            changes: issue.changes,
            checks: try issue.checks.map { try link($0, at: issue.location) },
            resolvedBy: resolvedBy.sorted(),
            location: issue.location
        )
    }

    private func link(
        _ check: FigureCheck,
        at location: Position?
    ) throws -> LinkedFigureCheck {
        let owner = try check.owner.map { try entities.resolve($0, at: location).key }
        if let owner, entities.byFull[owner]?.ownership == nil {
            throw RecordError.notAnOwner(owner.identifier(displaying: .fullchain), at: location)
        }
        return LinkedFigureCheck(
            figure: check.figure,
            owner: owner,
            period: check.period,
            against: check.against,
            difference: check.difference
        )
    }

    private func checkEntries(
        _ ids: [Int],
        at location: Position?
    ) throws {
        for id in ids where !entries.contains(id) {
            throw RecordError.unknownEntry(id, at: location)
        }
    }
}
