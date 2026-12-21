import Errors
import Foundation
import Position

extension Optional where Wrapped == Position {
    /// `In entries/2026/2/4/main.ec:12:5.`, as the reason of an error.
    var place: String? {
        map { "In \($0)." }
    }
}

public enum EntityStoreError: SemanticError, ErrorNamespaced, CustomStringConvertible, Sendable {
    case duplicateKey(EntityKey)
    case notFound(ref: String, at: Position? = nil)
    case ambiguousAlias(alias: String, candidates: [String], at: Position? = nil)

    public static let errorNamespace = "accounting.entities"

    public var errorCode: String {
        switch self {
        case .duplicateKey: "duplicate"
        case .notFound: "unknown"
        case .ambiguousAlias: "ambiguous"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .duplicateKey(let key):
            .init(
                message: "The entity \(key.identifier(displaying: .fullchain)) is defined twice.",
                recoverySuggestion: "Remove one definition, or give it another alias."
            )

        case .notFound(let reference, let location):
            .init(
                message: "There is no entity \(reference).",
                reason: location.place,
                recoverySuggestion: "Check the spelling, or define it in config/entities/."
            )

        case .ambiguousAlias(let alias, let candidates, let location):
            .init(
                message: "The entity \(alias) can mean \(candidates.joined(separator: ", ")).",
                reason: location.place,
                recoverySuggestion: "Write one of these in full."
            )
        }
    }

    public var description: String {
        errorPresentation.line
    }
}

public enum AccountStoreError: SemanticError, ErrorNamespaced, CustomStringConvertible, Sendable {
    case duplicateCode(String, at: Position?)
    case notFound(code: String, at: Position?)
    case invalidReference(path: [String], at: Position?)
    case missingRequiredForNewAccount(code: String, missing: String, at: Position?)
    case empty(at: Position?)
    case compiledChartIndexEmpty
    case inconsistentChartIndex
    case hierarchyIssue(problem: RGSIdentifierHierarchy.Problem, at: Position?)

    public static let errorNamespace = "accounting.accounts"

    public var errorCode: String {
        switch self {
        case .duplicateCode: "duplicate"
        case .notFound: "unknown"
        case .invalidReference: "invalid_reference"
        case .missingRequiredForNewAccount: "incomplete"
        case .empty: "no_chart"
        case .compiledChartIndexEmpty: "empty_chart"
        case .inconsistentChartIndex: "inconsistent_chart"
        case .hierarchyIssue: "invalid_hierarchy"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .duplicateCode(let code, let location):
            .init(
                message: "The account \(code) is in the chart twice.",
                reason: location.place
            )

        case .notFound(let code, let location):
            .init(
                message: "There is no account \(code) in the chart of accounts.",
                reason: location.place,
                recoverySuggestion: "Check the RGS code."
            )

        case .invalidReference(let path, let location):
            .init(
                message: "\(path.joined(separator: ".")) isn't an account.",
                reason: location.place
            )

        case .missingRequiredForNewAccount(let code, let missing, let location):
            .init(
                message: "The new account \(code) lacks \(missing).",
                reason: location.place
            )

        case .empty(let location):
            .init(
                message: "There is no chart of accounts\(location?.file.map { " at \($0)" } ?? "").",
                recoverySuggestion: "Put it there, or change the chart in config/settings.ec."
            )

        case .compiledChartIndexEmpty:
            .init(message: "The chart of accounts is empty.")

        case .inconsistentChartIndex:
            .init(message: "The chart's index doesn't match its accounts.")

        case .hierarchyIssue(let problem, let location):
            .init(
                message: "The account \(problem.childCode) (level \(problem.childLevel)) doesn't fit in the chart: \(problem).",
                reason: location.place,
                recoverySuggestion: "Its parent must be a prefix of its code, one level up."
            )
        }
    }

    public var description: String {
        errorPresentation.line
    }
}

public enum TransactionStoreError: SemanticError, ErrorNamespaced, CustomStringConvertible, Sendable {
    case missingID
    case duplicateID(Int)
    case notFound(id: Int, at: Position? = nil)

    public static let errorNamespace = "accounting.transactions"

    public var errorCode: String {
        switch self {
        case .missingID: "missing_id"
        case .duplicateID: "duplicate"
        case .notFound: "unknown"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .missingID:
            .init(message: "A transaction has no id.")

        case .duplicateID(let id):
            .init(
                message: "The transaction \(id) is defined twice.",
                recoverySuggestion: "Give one of them another id."
            )

        case .notFound(let id, let location):
            .init(
                message: "There is no transaction \(id).",
                reason: location.place,
                recoverySuggestion: "Define it in transactions/, or remove the reference."
            )
        }
    }

    public var description: String {
        errorPresentation.line
    }
}
