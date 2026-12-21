import Accounting
import AccountingParsers
import Foundation
import Position
import Workspace

public struct EntryCompiler: Sendable {
    public let project: EntryCompilerProject
    public let parsers: EntryCompilerParsers
    public let settings: EntryCompilerSettings
    public let entities: EntityStore

    public init(root: URL, parsers: EntryCompilerParsers = .default) throws {
        self.project = .init(root: root)
        self.parsers = parsers
        self.settings = try parsers.makeSettings(root)
        self.entities = try EntityStoreLoader.load(
            from: self.project,
            settings: settings,
            verbose: false
        )
    }

    public init(workspace context: WorkspaceContext, parsers: EntryCompilerParsers = .default) throws {
        self.project = EntryCompilerProject(workspace: context)
        self.parsers = parsers
        self.settings = try EntryCompilerSettingsLoader.load(from: self.project)
        self.entities = try EntityStoreLoader.load(
            from: self.project,
            settings: settings,
            verbose: false
        )
    }

    public func lex(
        _ source: String
    ) -> [EntryCompilerToken] {
        lexDetailed(source).tokens
    }

    public func lexDetailed(
        _ source: String,
        flavor: EntryCompilerLexingFlavor = .fallback
    ) -> EntryCompilerLexResult {
        var lx = EntryCompilerLexer(source: source, flavor: flavor)
        return lx.collectLexResult()
    }

    public func parseEntries(
        _ source: String,
        filePath: String? = nil
    ) throws -> [Entry] {
        try ECEntriesReader(timeZone: settings.entry.defaultTimezone).read(source, filePath: filePath)
    }
}
