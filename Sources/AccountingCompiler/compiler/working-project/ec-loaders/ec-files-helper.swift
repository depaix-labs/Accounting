import Foundation

public enum ECFilesError: LocalizedError, Equatable {
    case missingFolder(String)
    case unreadable(String, String)

    public var errorDescription: String? {
        switch self {
        case .missingFolder(let path):
            "There is no folder \(path), so there is nothing to compile."
        case .unreadable(let path, let reason):
            "Can't read \(path): \(reason)"
        }
    }
}

/// Every `.ec` file under `root`, sorted by path. A folder that can't be read is an error:
/// skipping it would leave its entries out of the figures.
internal func ecFiles(
    at root: URL
) throws -> [URL] {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory),
          isDirectory.boolValue else {
        return []
    }

    var failure: ECFilesError?
    let files = FileManager.default.enumerator(
        at: root,
        includingPropertiesForKeys: nil,
        errorHandler: { url, error in
            failure = .unreadable(url.path, error.localizedDescription)
            return false
        }
    )

    var urls: [URL] = []
    while let url = files?.nextObject() as? URL {
        if url.pathExtension == "ec" {
            urls.append(url)
        }
    }

    if let failure {
        throw failure
    }

    return urls.sorted {
        $0.path < $1.path
    }
}
