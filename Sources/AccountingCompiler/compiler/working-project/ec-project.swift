import Accounting
import Foundation
import IO
import Path
import Primitives
import Arguments
import Workspace

public struct EntryCompilerProject: Sendable {
    public let root: URL
    /// Nil only for an explicitly trusted local URL project.
    public let workspaceContext: WorkspaceContext?

    public init(root: URL) {
        self.root = root.standardizedFileURL
        self.workspaceContext = nil
    }

    /// Workspace permissions are supplied by the invoking host; no implicit grants.
    public init(workspace context: WorkspaceContext) {
        self.root = context.absoluteURL
        self.workspaceContext = context
    }
}

extension EntryCompilerProject {
    public enum Scope: String, Sendable, CaseIterable, StringParsableEnum, ArgumentValue {
        case entries
        case config
        case transactions
        case documents
        case changes
        case issues
        case all

        public var folders: [PathTreeDirectoryAddress] {
            switch self {
            case .entries: [ProjectLayout.entries]
            case .config: [ProjectLayout.config]
            case .transactions: [ProjectLayout.transactions]
            case .documents: [ProjectLayout.documents]
            case .changes: [ProjectLayout.changes]
            case .issues: [ProjectLayout.issues]
            case .all:
                [
                    ProjectLayout.entries,
                    ProjectLayout.config,
                    ProjectLayout.transactions,
                    ProjectLayout.documents,
                    ProjectLayout.changes,
                    ProjectLayout.issues,
                ]
            }
        }
    }

    public func urls(_ scope: Scope) -> [URL] {
        scope.folders.map { url($0) }
    }

    public func contains(
        _ folder: PathTreeDirectoryAddress
    ) -> Bool {
        (try? FileInspector(url(folder)).inspect())?.kind == .directory
    }

    /// A folder is a project when it has `entries/` or `config/`.
    public var hasRecognizedRootShape: Bool {
        contains(ProjectLayout.entries) || contains(ProjectLayout.config)
    }

    public static func findRoot(
        startingAt start: URL,
        hops: Int = 4
    ) -> URL? {
        var current = start.standardizedFileURL

        for _ in 0...hops {
            let candidate = EntryCompilerProject(root: current)

            if candidate.hasRecognizedRootShape {
                return candidate.root
            }

            let parent = current.deletingLastPathComponent()

            if parent.path == current.path {
                break
            }

            current = parent
        }

        return nil
    }

    public static func resolveRoot(
        from explicitOrWorkingDirectory: String?,
        defaultingTo workingDirectory: String = FileManager.default.currentDirectoryPath,
        hops: Int = 4
    ) -> URL {
        let start = URL(
            fileURLWithPath: explicitOrWorkingDirectory ?? workingDirectory,
            isDirectory: true
        )

        return findRoot(
            startingAt: start,
            hops: hops
        ) ?? start.standardizedFileURL
    }
}
