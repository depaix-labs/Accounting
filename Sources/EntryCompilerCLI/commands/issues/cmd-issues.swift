import Accounting
import AccountingCompiler
import Arguments
import Foundation

enum IssuesCommand: BoundArgumentCommand {
    static let name = "issues"

    struct Options: ArgumentGroup {
        @Group("project")
        var project: ProjectOptions

        @Flag("all", help: "Resolved issues too.")
        var all: Bool

        @Opt("entry", help: "Only issues about this entry, open and resolved.")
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

        let issues = context.result.issues.filter { issue in
            if let entry = options.entry {
                return issue.entries.contains(entry)
            }
            return options.all || issue.isOpen
        }

        print(
            IssuesPrinter.renderText(
                issues,
                timeZone: context.calendar.timeZone
            )
        )
    }
}
