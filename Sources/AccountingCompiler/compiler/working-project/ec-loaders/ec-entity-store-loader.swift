import Accounting
import AccountingParsers
import Foundation

public enum EntityStoreLoader {
    public static func load(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings,
        verbose: Bool = false,
        trace: Bool = true
    ) throws -> EntityStore {
        let root = project.url(ProjectLayout.entities)
        var builder = EntityStoreBuilder()

        for url in try project.ecFileURLs(at: root) {
                let src = try project.readECSource(at: url)
                var lx = EntryCompilerLexer(source: src, flavor: .entities)

                let prepared = try lx.prepareTokenStream(
                    trace: trace,
                    filePath: url.path
                )

                let defs = try EntryCompilerEntitiesFileParser(
                    tokens: prepared.tokens,
                    defaultTZ: settings.entry.defaultTimezone,
                    fileURL: url,
                    lineMap: prepared.lineMap,
                    spanMap: prepared.spanMap,
                    verbose: verbose
                )
                .parseEntitiesFile()

                for d in defs {
                    try builder.add(d)
                }

                if verbose {
                    fputs("  ✓ \(url.lastPathComponent): \(defs.count) def(s)\n", stderr)
                }
        }

        let store = builder.freeze()
        try store.validateOwnershipTimeline(timeZone: settings.entry.defaultTimezone)
        return store
    }

    public static func load(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings,
        verbose: Bool = false,
        trace: Bool = true
    ) async throws -> EntityStore {
        let root = project.url(ProjectLayout.entities)
        let urls = try project.ecFileURLs(at: root)

        if urls.isEmpty {
            return EntityStoreBuilder().freeze()
        }

        struct FileEntities: Sendable {
            let file: URL
            let defs: [EntityDef]
        }

        let perFile: [FileEntities] = try await withThrowingTaskGroup(
            of: FileEntities.self
        ) { group in
            for url in urls {
                group.addTask {
                    let src = try project.readECSource(at: url)
                    var lx = EntryCompilerLexer(source: src, flavor: .entities)

                    let prepared = try lx.prepareTokenStream(
                        trace: trace,
                        filePath: url.path
                    )

                    let defs = try EntryCompilerEntitiesFileParser(
                        tokens: prepared.tokens,
                        defaultTZ: settings.entry.defaultTimezone,
                        fileURL: url,
                        lineMap: prepared.lineMap,
                        spanMap: prepared.spanMap,
                        verbose: verbose
                    )
                    .parseEntitiesFile()

                    if verbose {
                        fputs("  ✓ \(url.lastPathComponent): \(defs.count) def(s)\n", stderr)
                    }

                    return FileEntities(file: url, defs: defs)
                }
            }

            var out: [FileEntities] = []
            for try await fe in group {
                out.append(fe)
            }
            return out
        }

        var builder = EntityStoreBuilder()
        for fe in perFile {
            for d in fe.defs {
                try builder.add(d)
            }
        }

        let store = builder.freeze()
        try store.validateOwnershipTimeline(timeZone: settings.entry.defaultTimezone)
        return store
    }
}
