import Accounting
import AccountingCompiler
import Arguments
import Foundation

enum FiguresCommand: BoundArgumentCommand {
    static let name = "figures"

    struct Options: ArgumentGroup {
        @Group("project")
        var project: ProjectOptions

        @Opt("period", help: "2023, 2025Q3 or 2023-06 (default: this year).")
        var period: String?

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

        let written = options.period ?? "\(context.calendar.component(.year, from: Date()))"
        guard let period = FigurePeriod(written) else {
            throw EntryCompilerCLIError.validation("'\(written)' isn't a period; write 2023, 2025Q3 or 2023-06.")
        }

        var figures = try Figures(context.result, calendar: context.calendar)
        print(try FiguresPrinter.renderText(&figures, in: period))
    }
}
