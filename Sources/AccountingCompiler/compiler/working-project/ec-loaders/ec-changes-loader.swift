import Accounting
import AccountingParsers
import Foundation

public enum ChangesLoader {
    /// None when the project has no `changes/`.
    public static func load(
        from project: EntryCompilerProject,
        timeZone: TimeZone
    ) throws -> [Change] {
        let reader = ECChangesReader(timeZone: timeZone)

        return try project.ecFileURLs(at: project.url(ProjectLayout.changes)).flatMap { url in
            try reader.read(try project.readECSource(at: url), filePath: url.path)
        }
    }
}
