import Foundation
import Accounting
import AccountingCompiler
import AccountingParsers

func eclspResolveProjectRoot(
    forDocumentURI uri: String,
    initializeRootURI: String?
) -> URL? {
    if let url = fileURL(from: uri) {
        let base = url.hasDirectoryPath ? url : url.deletingLastPathComponent()

        if let found = EntryCompilerProject.findRoot(startingAt: base) {
            return found
        }
    }

    if let initializeRootURI,
       let url = fileURL(from: initializeRootURI) {
        let base = url.hasDirectoryPath ? url : url.deletingLastPathComponent()
        return EntryCompilerProject.findRoot(startingAt: base) ?? base
    }

    return nil
}

func fileURL(
    from uri: String
) -> URL? {
    if uri.hasPrefix("file://") {
        return URL(string: uri)
    }

    if uri.hasPrefix("/") {
        return URL(fileURLWithPath: uri)
    }

    return nil
}

func inferFlavor(
    forDocumentURI uri: String
) -> EntryCompilerLexingFlavor {
    guard let url = fileURL(from: uri) else {
        return .fallback
    }

    let path = url.path

    if path.hasSuffix("/config/settings.ec") {
        return .settings
    }

    if path.contains("/config/accounts/") {
        return .accounts
    }

    if path.contains("/config/entities/") {
        return .entities
    }

    if path.contains("/transactions/") {
        return .transactions
    }

    if path.contains("/documents/") {
        return .documents
    }

    if path.contains("/changes/") {
        return .changes
    }

    if path.contains("/issues/") {
        return .issues
    }

    if path.contains("/entries/") {
        return .entries
    }

    return .fallback
}
