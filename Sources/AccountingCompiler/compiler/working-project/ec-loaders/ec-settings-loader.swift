import Accounting
import AccountingParsers
import Foundation

public enum EntryCompilerSettingsLoaderError: Error, LocalizedError, Sendable {
    case fileNotFound(URL)
    case fileEmpty(URL)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let url): 
            return """
            settings.ec not found at: \(url.path)
            note: ensure this is a valid accounting directory project
            """
        case .fileEmpty(let url):    
            return "settings.ec is empty at: \(url.path)"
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
        let url = project.url(.config, .settings)
        try project.require(url, capability: .read)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw EntryCompilerSettingsLoaderError.fileNotFound(url)
        }
        let src = try project.readECSource(at: url)
        guard src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            throw EntryCompilerSettingsLoaderError.fileEmpty(url)
        }

        var lexer = EntryCompilerLexer(source: src, flavor: .settings)

        let prepared = try lexer.prepareTokenStream(
            trace: trace,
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
