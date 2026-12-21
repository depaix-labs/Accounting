import Accounting
import Foundation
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

    public enum Base: String, Sendable, StringParsableEnum {
        case config
        case entries
        case statements
        case documents
        case transactions
        case test
    }

    public func url(_ base: Base) -> URL {
        return root.appendingPathComponent(base.rawValue, isDirectory: true)
    }

    public enum Sub: String, Specification, StringParsableEnum {
        case accounts
        case entities
        case resources
        case aggregation
        case settings 

        public var type: ComponentType {
            switch self {
            case    .accounts,
            	    .entities,
            	    .resources:
                return .directory

            case .aggregation,
                    .settings:
                return .file
            }
        }

        public var path_element: String {
            return self.rawValue + self.type.path_extension
        }
    }

    public func url(_ base: Base,_ sub: Sub) -> URL {
        var dir = self.url(base)

        dir = dir.appendingPathComponent(sub.path_element, isDirectory: sub.type.is_directory)
        
        return dir
    }

    public func resource(finding component: String, version: ChartVersion) -> URL {
        var dir = url(.config, .resources)
        dir = dir.appendingPathComponent(component, isDirectory: true)

        let filename = version.filename(
            version: true,
            separator: "_",
            ext: .json
        )
        return dir.appendingPathComponent(filename, isDirectory: false)
    }

    public func statements(_ base: Base = .statements) -> URL {
        return url(base)
    }
}

// include subpaths?
// config/resources/rgs/v3_8.json -> source of RGSNode objects array

extension EntryCompilerProject {
    public enum Scope: String, Sendable, CaseIterable, StringParsableEnum, ArgumentValue {
        case entries
        case config
        case transactions
        case documents
        case all

        public var bases: [Base] {
            switch self {
            case .entries:
                return [.entries]
            case .config:
                return [.config]
            case .transactions:
                return [.transactions]
            case .documents:
                return [.documents]
            case .all:
                return [
                    .entries,
                    .config,
                    .transactions,
                    .documents
                ]
            }
        }
    }

    public func urls(_ scope: Scope) -> [URL] {
        scope.bases.map(url)
    }

    public func containsBase(
        _ base: Base,
        fileManager: FileManager = .default
    ) -> Bool {
        var isDirectory: ObjCBool = false

        let path = url(base).path
        return fileManager.fileExists(
            atPath: path,
            isDirectory: &isDirectory
        ) && isDirectory.boolValue
    }

    public var hasRecognizedRootShape: Bool {
        containsBase(.entries) || containsBase(.config)
    }

    public static func findRoot(
        startingAt start: URL,
        hops: Int = 4,
        fileManager: FileManager = .default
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
