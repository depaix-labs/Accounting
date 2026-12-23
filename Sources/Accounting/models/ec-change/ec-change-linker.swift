import Errors
import Foundation
import Position

public enum ChangeError: SemanticError, ErrorNamespaced, Equatable, Sendable {
    case duplicateID(Int, at: Position?)
    case unknownEntry(Int, at: Position?)
    case unknownChange(Int, at: Position?)
    case notADecision(Int, at: Position?)
    case notADiscrepancy(Int, at: Position?)
    case discrepancyResolves(at: Position?)
    case refersToLater(Int, at: Position?)

    public static let errorNamespace = "accounting.changes"

    public var errorCode: String {
        switch self {
        case .duplicateID: "duplicate"
        case .unknownEntry: "unknown_entry"
        case .unknownChange: "unknown_change"
        case .notADecision: "not_a_decision"
        case .notADiscrepancy: "not_a_discrepancy"
        case .discrepancyResolves: "discrepancy_resolves"
        case .refersToLater: "refers_to_later"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .duplicateID(let id, let location):
            .init(
                message: "The change \(id) is defined twice.",
                reason: location.place,
                recoverySuggestion: "Give one of them another id."
            )

        case .unknownEntry(let id, let location):
            .init(message: "There is no entry \(id).", reason: location.place)

        case .unknownChange(let id, let location):
            .init(message: "There is no change \(id).", reason: location.place)

        case .notADecision(let id, let location):
            .init(message: "A change follows decisions, and \(id) isn't one.", reason: location.place)

        case .notADiscrepancy(let id, let location):
            .init(message: "A change resolves discrepancies, and \(id) isn't one.", reason: location.place)

        case .discrepancyResolves(let location):
            .init(
                message: "A discrepancy can't resolve another one.",
                reason: location.place,
                recoverySuggestion: "Resolve it with a correction or a decision."
            )

        case .refersToLater(let id, let location):
            .init(message: "It refers to the change \(id), which is later or the change itself.", reason: location.place)
        }
    }
}

/// Looks up everything a change refers to, so a record can't outlive what it is about.
public struct ChangeLinker: Sendable {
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

    /// Sorted by date, then id.
    public func link(
        _ changes: [Change]
    ) throws -> [LinkedChange] {
        var known: [Int: Change] = [:]
        for change in changes where known.updateValue(change, forKey: change.id) != nil {
            throw ChangeError.duplicateID(change.id, at: change.location)
        }

        var resolvedBy: [Int: [Int]] = [:]
        for change in changes {
            for id in change.resolves {
                resolvedBy[id, default: []].append(change.id)
            }
        }

        return try changes
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
            .map { change in
                do {
                    return try link(change, among: known, resolvedBy: resolvedBy[change.id] ?? [])
                } catch {
                    throw error.inContext("reading change \(change.id)")
                }
            }
    }

    private func link(
        _ change: Change,
        among known: [Int: Change],
        resolvedBy: [Int]
    ) throws -> LinkedChange {
        for id in change.entries where !entries.contains(id) {
            throw ChangeError.unknownEntry(id, at: change.location)
        }

        func earlier(_ id: Int) throws -> Change {
            guard let other = known[id] else {
                throw ChangeError.unknownChange(id, at: change.location)
            }
            guard other.id != change.id, other.date <= change.date else {
                throw ChangeError.refersToLater(id, at: change.location)
            }
            return other
        }

        for id in change.follows {
            guard try earlier(id).kind == .decision else {
                throw ChangeError.notADecision(id, at: change.location)
            }
        }

        if change.kind == .discrepancy, !change.resolves.isEmpty {
            throw ChangeError.discrepancyResolves(at: change.location)
        }
        for id in change.resolves {
            guard try earlier(id).kind == .discrepancy else {
                throw ChangeError.notADiscrepancy(id, at: change.location)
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
            resolvedBy: resolvedBy.sorted(),
            location: change.location
        )
    }
}
