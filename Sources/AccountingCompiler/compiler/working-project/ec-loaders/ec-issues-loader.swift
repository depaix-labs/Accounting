import Accounting
import AccountingParsers
import Foundation

public enum IssuesLoader {
    /// None when the project has no `issues/`.
    public static func load(
        from project: EntryCompilerProject,
        timeZone: TimeZone
    ) throws -> [Issue] {
        let reader = ECIssuesReader(timeZone: timeZone)

        return try project.ecFileURLs(at: project.url(ProjectLayout.issues)).flatMap { url in
            try reader.read(try project.readECSource(at: url), filePath: url.path)
        }
    }
}
