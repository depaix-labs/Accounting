import Accounting
import AccountingCompiler
import Arguments
import Foundation

enum IssuesCommand: ArgumentCommand {
    static let name = "issues"
    static let defaultChild = IssuesListCommand.self

    static let children: [ArgumentCommandType] = [
        IssuesListCommand.self,
        IssuesCheckCommand.self,
    ]
}

enum IssuesListCommand: BoundArgumentCommand {
    static let name = "list"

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

/// Calculates every written difference again. Fails when one grew, turned round or came back.
enum IssuesCheckCommand: BoundArgumentCommand {
    static let name = "check"

    struct Options: ArgumentGroup {
        @Group("project")
        var project: ProjectOptions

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

        let checks = try IssueChecker.run(context.result, calendar: context.calendar)
        print(IssueCheckPrinter.renderText(checks))

        let problems = checks.filter(\.isProblem).map { "\($0.issue.id)" }
        guard problems.isEmpty else {
            throw EntryCompilerCLIError.validation(
                "Worse than written, or back after a correction: issue \(problems.joined(separator: ", "))."
            )
        }
    }
}
