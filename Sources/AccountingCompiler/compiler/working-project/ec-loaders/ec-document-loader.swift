import Accounting
import AccountingParsers
import Foundation
import Position

public enum ECDocumentLoader {
    public static func load(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings,
        verbose: Bool = false,
        trace: Bool = true
    ) throws -> [ECDocument] {
        let root = project.url(ProjectLayout.documents)
        let urls = try project.ecFileURLs(at: root)

        if urls.isEmpty {
            return []
        }

        var out: [ECDocument] = []

        for url in urls {
            let src = try project.readECSource(at: url)
            var lx = EntryCompilerLexer(source: src, flavor: .documents)

            let prepared = try lx.prepareTokenStream(
                trace: trace,
                filePath: url.path
            )

            let parser = ECDocumentFileParser(
                core: .init(
                    tokens: prepared.tokens,
                    filePath: url.path,
                    lineMap: prepared.lineMap,
                    spanMap: prepared.spanMap,
                    verbose: verbose
                ),
                defaultTimeZone: settings.entry.defaultTimezone,
                fileURL: url
            )

            let parsed = try parser.parseDocumentsFile()
            out.append(contentsOf: parsed)

            if verbose {
                fputs("  ✓ \(url.lastPathComponent): \(parsed.count) document(s)\n", stderr)
            }
        }

        return out
    }
}
