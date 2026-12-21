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
let parsed = try ECDocumentsReader(timeZone: settings.entry.defaultTimezone).read(src, filePath: url.path)
            out.append(contentsOf: parsed)

            if verbose {
                fputs("  ✓ \(url.lastPathComponent): \(parsed.count) document(s)\n", stderr)
            }
        }

        return out
    }
}
