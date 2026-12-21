import Accounting
import AccountingParsers
import Errors
import Foundation
import IO

public enum EntryCompilerSettingsLoaderError: SemanticError, ErrorNamespaced, Sendable {
    case fileNotFound(URL)
    case fileEmpty(URL)

    public static let errorNamespace = "accounting.settings"

    public var errorCode: String {
        switch self {
        case .fileNotFound: "missing"
        case .fileEmpty: "empty"
        }
    }

    public var errorPresentation: ErrorPresentation {
        switch self {
        case .fileNotFound(let url):
            .init(
                message: "There are no settings at \(url.path).",
                recoverySuggestion: "Run ec in a folder with books, or name it with --project."
            )

        case .fileEmpty(let url):
            .init(message: "The settings at \(url.path) are empty.")
        }
    }
}

public enum EntryCompilerSettingsLoader {
    public static func load(
        from projectRoot: URL,
        trace: Bool = true
    ) throws -> EntryCompilerSettings {
        try load(from: EntryCompilerProject(root: projectRoot), trace: trace)
    }

    public static func load(
        from project: EntryCompilerProject,
        trace: Bool = true
    ) throws -> EntryCompilerSettings {
        let url = project.url(ProjectLayout.settings)
        try project.require(url, capability: .read)
        guard FileSystem.default.exists(url) else {
            throw EntryCompilerSettingsLoaderError.fileNotFound(url)
        }
        let src = try project.readECSource(at: url)
        guard src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            throw EntryCompilerSettingsLoaderError.fileEmpty(url)
        }

        var lexer = EntryCompilerLexer(source: src, flavor: .settings)

        let prepared = try lexer.prepareTokenStream(
            filePath: url.path
        )

        let parser = EntryCompilerSettingsParser(
            tokens: prepared.tokens,
            fileURL: url,
            lineMap: prepared.lineMap,
            spanMap: prepared.spanMap
        )

        return try parser.parseSettingsBlock()
    }
}
