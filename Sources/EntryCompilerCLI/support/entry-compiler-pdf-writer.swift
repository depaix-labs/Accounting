import Accounting
import AccountingCompiler
import Foundation
import IO
import Interfaces

enum EntryCompilerPDFWriter {
    static func write(
        root: URL,
        filename: String,
        html: String,
        options: PDFOptions
    ) async throws {
        let folder = EntryCompilerProject(root: root).url(.statements)

        try await write(
            html,
            to: folder.appendingPathComponent(filename),
            margins: options.margins,
            dryRun: options.dryRun
        )
    }

    static func write(
        _ html: String,
        to file: URL,
        margins: Double,
        dryRun: Bool
    ) async throws {
        let replaces = FileSystem.default.exists(file)

        guard !dryRun else {
            print("Would \(replaces ? "replace" : "create") \(file.path)")
            print("Dry run: nothing was written.")
            return
        }

        try FileSystem.default.directory.create(file.deletingLastPathComponent())
        try await html.weasyPDF(
            css: CSSPageSetting(
                margins: CSSMargins(margins)
            ),
            destination: file.path
        )

        guard FileSystem.default.exists(file) else {
            throw EntryCompilerCLIError.validation(
                "The PDF renderer finished without writing \(file.path)."
            )
        }

        print("\(replaces ? "Replaced" : "Created") \(file.path)")
    }
}
