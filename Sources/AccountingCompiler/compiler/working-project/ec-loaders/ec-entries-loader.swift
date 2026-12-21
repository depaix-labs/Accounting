import Accounting
import AccountingParsers
import Foundation
import Primitives


public enum EntryCompilerEntriesLoader {
    public static func load(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings,
        allowCollisions: Bool = false,
        onCollision: ((Int, String, String) -> Void)? = nil,
        trace: Bool = true,
        verbose: Bool = false
    ) throws -> [Entry] {
        let root = project.url(ProjectLayout.entries)
        guard project.contains(ProjectLayout.entries) else {
            throw ECFilesError.missingFolder(root.path)
        }
        var out: [Entry] = []
        var seen: [Int: String] = [:]     // id → first location (file:line:col)

        for url in try project.ecFileURLs(at: root) {
            let src = try project.readECSource(at: url)
            var lx = EntryCompilerLexer(source: src, flavor: .entries)

            let prepared = try lx.prepareTokenStream(
                trace: trace,
                filePath: url.path
            )

            let parser = EntryCompilerEntriesParser(
                tokens: prepared.tokens,
                defaultTimeZone: settings.entry.defaultTimezone,
                fileURL: url,
                lineMap: prepared.lineMap,
                spanMap: prepared.spanMap,

                verbose: verbose
            )
            let entries = try parser.parseEntries()

            // check uniqueness
            for en in entries {
                guard let id = en.id else {
                    throw EntryCompilerIntegrityError.missingEntryID(
                        location: en.location?.description ?? url.path
                    )
                }
                let here = en.location?.description ?? url.path  // "file:line:col"
                if let first = seen[id] {
                    if !allowCollisions {
                        throw EntryCompilerIntegrityError.idCollision(
                            kind: .entry, id: id, paths: [first, here]
                        )
                    }
                    onCollision?(id, first, here)
                }
                seen[id] = here
            }
            out.append(contentsOf: entries)
        }
        return out
    }

    public static func load(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings,
        allowCollisions: Bool = false,
        onCollision: ((Int, String, String) -> Void)? = nil,
        trace: Bool = true,
        verbose: Bool = false
    ) async throws -> [Entry] {
        let root = project.url(ProjectLayout.entries)
        guard project.contains(ProjectLayout.entries) else {
            throw ECFilesError.missingFolder(root.path)
        }
        let urls = try project.ecFileURLs(at: root)

        if urls.isEmpty {
            return []
        }

        struct FileEntries: Sendable {
            let file: URL
            let entries: [Entry]
        }

        let perFile: [FileEntries] = try await withThrowingTaskGroup(
            of: FileEntries.self
        ) { group in
            for url in urls {
                group.addTask {
                    let src = try project.readECSource(at: url)
                    var lx = EntryCompilerLexer(source: src, flavor: .entries)

                    let prepared = try lx.prepareTokenStream(
                        trace: trace,
                        filePath: url.path
                    )

                    let parser = EntryCompilerEntriesParser(
                        tokens: prepared.tokens,
                        defaultTimeZone: settings.entry.defaultTimezone,
                        fileURL: url,
                        lineMap: prepared.lineMap,
                        spanMap: prepared.spanMap,

                        verbose: verbose
                    )
                    let entries = try parser.parseEntries()
                    return FileEntries(file: url, entries: entries)
                }
            }

            var out: [FileEntries] = []
            for try await fe in group {
                out.append(fe)
            }
            return out
        }

        var seen: [Int: String] = [:]
        var out: [Entry] = []

        for fe in perFile.sorted(by: { $0.file.path < $1.file.path }) {
            for en in fe.entries {
                guard let id = en.id else {
                    throw EntryCompilerIntegrityError.missingEntryID(
                        location: en.location?.description ?? fe.file.path
                    )
                }
                let here = en.location?.description ?? fe.file.path
                if let first = seen[id] {
                    if !allowCollisions {
                        throw EntryCompilerIntegrityError.idCollision(
                            kind: .entry,
                            id: id,
                            paths: [first, here]
                        )
                    }
                    onCollision?(id, first, here)
                }
                seen[id] = here
            }
            out.append(contentsOf: fe.entries)
        }


        return out
    }

}

extension EntryCompilerEntriesLoader {
    public static func idCollisionString(
        id: Int,
        firstSeen: String,
        conflict: String
    ) -> String {
        return """
        ID COLLISION: \(id)
            \(firstSeen)
            \(conflict)
        """
    }
}

public final class CollisionReporter {
    private var seen = Set<String>() // key = "\(id)|\(first)|\(here)"

    public init() {}

    public func callback() -> (Int, String, String) -> Void {
        return { [weak self] id, first, here in
            guard let self = self else { return }
            let key = "\(id)|\(first)|\(here)"
            guard self.seen.insert(key).inserted else { return } // print once
            let msg = EntryCompilerEntriesLoader.idCollisionString(
                id: id, firstSeen: first, conflict: here
            )
            fputs(msg + "\n", stderr)
        }
    }
}

