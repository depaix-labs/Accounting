import Errors
import Foundation
import IO

public enum ECFilesError: SemanticError, ErrorNamespaced, Equatable, Sendable {
    case missingFolder(String)

    public static let errorNamespace = "accounting.files"

    public var errorCode: String {
        "missing_folder"
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .missingFolder(let path):
            .init(
                message: "There is no folder \(path), so there is nothing to compile.",
                recoverySuggestion: "Run ec in the project folder, or name it with --project."
            )
        }
    }
}

/// Every `.ec` file under `root`, sorted by path; none when the folder doesn't exist.
/// A folder that can't be read is an error: skipping it would leave its entries out of the figures.
internal func ecFiles(
    at root: URL
) throws -> [URL] {
    guard try FileInspector(root).inspect().kind == .directory else {
        return []
    }

    return try FileSystem.default.directory.entries(root, recursive: true)
        .map(\.url)
        .filter { $0.pathExtension == "ec" }
        .sorted { $0.path < $1.path }
}
