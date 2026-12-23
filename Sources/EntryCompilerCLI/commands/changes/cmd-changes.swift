import Accounting
import AccountingCompiler
import Arguments
import Foundation

enum ChangesCommand: BoundArgumentCommand {
    static let name = "changes"

    struct Options: ArgumentGroup {
        @Group("project")
        var project: ProjectOptions

        @Flag("open", help: "Only discrepancies that nothing resolves yet.")
        var open: Bool

        @Opt("entry", help: "Only changes about this entry.")
        var entry: Int?

        @Flag("trace")
        var trace: Bool

        init() {}
    }

    static func run(
        _ options: Options,
        invocation: ParsedInvocation
    ) async throws {
        let context = try await EntryCompilerCommandContextBuilder.build(
            project: options.project,
            trace: options.trace
        )

        let changes = context.result.changes.filter { change in
            (!options.open || change.isOpen)
                && (options.entry.map(change.entries.contains) ?? true)
        }

        print(
            ChangesPrinter.renderText(
                changes,
                timeZone: context.calendar.timeZone
            )
        )
    }
}
