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

        @Flag("by-owner", help: "The part of every owner.")
        var byOwner: Bool

        @Opt("owner", help: "The part of one owner, such as owner.name.")
        var owner: String?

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
        guard options.byOwner || options.owner != nil else {
            print(try FiguresPrinter.renderText(&figures, in: period))
            return
        }

        let all = figures.owners(in: period)
        let owners = all.filter { owner in
            guard let wanted = options.owner else { return true }
            let name = owner.identifier(displaying: .fullchain)
            return name == wanted || name.hasSuffix(".\(wanted)")
        }
        guard !owners.isEmpty else {
            let names = all.map { $0.identifier(displaying: .fullchain) }.joined(separator: ", ")
            throw EntryCompilerCLIError.validation("No owner '\(options.owner ?? "")' in \(period); there is \(names).")
        }
        print(try FiguresPrinter.renderText(&figures, in: period, owners: owners))
    }
}
