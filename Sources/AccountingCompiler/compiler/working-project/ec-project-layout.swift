import Accounting
import Foundation
import Path

/// Where everything in a project is. Every path `ec` reads or writes comes from here;
/// dated entry files come from `EntrySourcePath`.
///
///     config/     settings.ec, entities/, resources/<chart>/v<major>_<minor>.json
///     entries/    <year>/<quarter>/<month>/*.ec
///     transactions/, documents/
///     changes/    decisions and corrections
///     issues/     discrepancies, questions and what is missing
///     statements/ rendered reports
///     archive/    trash/<year>/<quarter>/<month>/
public enum ProjectLayout {
    public static let config: PathTreeDirectoryAddress = "config"
    public static let settings: PathTreeFileAddress = config.file("settings.ec")
    public static let entities: PathTreeDirectoryAddress = config.directory("entities")
    public static let resources: PathTreeDirectoryAddress = config.directory("resources")

    public static let entries: PathTreeDirectoryAddress = "entries"
    public static let transactions: PathTreeDirectoryAddress = "transactions"
    public static let documents: PathTreeDirectoryAddress = "documents"
    public static let changes: PathTreeDirectoryAddress = "changes"
    public static let issues: PathTreeDirectoryAddress = "issues"
    public static let statements: PathTreeDirectoryAddress = "statements"

    /// The chart of accounts: `config/resources/rgs/v3_8.json`.
    public static func chart(
        _ name: String,
        version: ChartVersion
    ) -> PathTreeFileAddress {
        resources
            .directory(name)
            .file(
                version.filename(
                    version: true,
                    separator: "_",
                    ext: .json
                )
            )
    }

    public static func statement(
        _ filename: String
    ) -> PathTreeFileAddress {
        statements.file(filename)
    }

    /// `entries/2026/2/4/depreciation.ec`, or the same place under `archive/trash`.
    public static func entry(
        _ filename: String,
        in period: EntrySourcePeriod,
        archived: Bool = false
    ) throws -> PathTreeFileAddress {
        PathTreeFileAddress(
            try EntrySourcePath.render(
                period: period,
                filenameStem: filename,
                archived: archived
            )
        )
    }
}

public extension EntryCompilerProject {
    func url<Kind>(
        _ address: PathTreeAddress<Kind>
    ) -> URL {
        root.appendingPathComponent(
            address.renderedPath,
            isDirectory: Kind.expectedType == .directory
        ).standardizedFileURL
    }
}
