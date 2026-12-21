import Accounting
import Errors
import Foundation
import Arguments

public enum EntryCompilerIntegrityError: SemanticError, ErrorNamespaced, CustomStringConvertible, Sendable {

    public enum IDKind: String, Codable, Sendable, ArgumentValue { 
        case transaction
        case entry 
    }

    public enum RefKind: String, Codable, Sendable, ArgumentValue { 
        case transactionRef 
        case entryRef 
    }

    /// Two or more files declare the same global integer id.
    case idCollision(kind: IDKind, id: Int, paths: [String])

    /// A reference points to a non-existent id.
    /// `contextPath` = file where the bad ref is found.
    case danglingReference(kind: RefKind, id: Int, contextPath: String)

    /// Without an id a copied entry can't be told from a second one.
    case missingEntryID(location: String)

    public static let errorNamespace = "accounting.integrity"

    public var errorCode: String {
        switch self {
        case .idCollision: "id_collision"
        case .danglingReference: "dangling_reference"
        case .missingEntryID: "missing_id"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .missingEntryID(let location):
            .init(
                message: "An entry has no id.",
                reason: "In \(location).",
                recoverySuggestion: "Give it a free one: ec id next."
            )

        case .idCollision(let kind, let id, let paths):
            .init(
                message: "The \(kind.rawValue) id \(id) is used \(paths.count) times.",
                reason: paths.map { "In \($0)." }.joined(separator: "\n"),
                recoverySuggestion: "Give one of them a free id, and update what refers to it."
            )

        case .danglingReference(let kind, let id, let path):
            .init(
                message: "There is no \(kind == .entryRef ? "entry" : "transaction") \(id).",
                reason: "In \(path).",
                recoverySuggestion: "Create it, or remove the reference."
            )
        }
    }

    public var description: String {
        errorPresentation.line
    }
}
