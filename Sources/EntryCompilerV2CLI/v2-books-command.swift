import Accounting
import AccountingCompiler
import AccountingV2Books
import Arguments
import Foundation

struct V2BooksOptions: ArgumentParsed, Sendable {
    typealias ArgumentPayload = Payload

    let project: String
    let limit: Int

    init(arguments: Payload) throws {
        self.project = arguments.project
        self.limit = arguments.limit
    }

    struct Payload: ArgumentGroup {
        @Opt("project", short: "p", default: ".", help: "The books to read.")
        var project: String

        @Opt("limit", default: 12, help: "Differences shown per period.")
        var limit: Int

        init() {}
    }
}

/// `ec_v2 books`: the books read by `ec`, calculated by `AccountingV2`, compared per closed period.
enum V2BooksCommand: ParsedArgumentCommand {
    typealias Options = V2BooksOptions
    static let name = "books"

    static func run(
        _ options: V2BooksOptions,
        invocation: ParsedInvocation
    ) async throws {
        let root = URL(fileURLWithPath: options.project).standardizedFileURL
        let result = try await EntryCompileDriver.compile(project: EntryCompilerProject(root: root))
        let settings = try EntryCompilerSettingsLoader.load(from: root, trace: false)
        let calendar = periodCalendar(timeZone: settings.entry.defaultTimezone)
        let books = try V2Books(result)

        print("ec_v2 books | \(books.ledger.journal.entries.count) entries (\(books.skippedEntries) without lines left out), \(books.ledger.count) postings, \(books.entities.count) entities, \(books.ownership == nil ? "no" : "with") ownership")

        let periods = V2Comparison.closedPeriods(entries: result.linked, calendar: calendar)
        var same = 0
        for report in try V2Comparison.compare(books, periods: periods, calendar: calendar) {
            guard !report.differences.isEmpty else {
                same += 1
                continue
            }
            print("\(report.label): \(report.differences.count) of \(report.compared) accounts differ")
            for difference in report.differences.prefix(options.limit) {
                print("  \(difference.code.padding(toLength: 18, withPad: " ", startingAt: 0)) ec \(difference.ec)  v2 \(difference.v2)  Δ \(difference.v2 - difference.ec)")
            }
        }
        print("\(same) of \(periods.count) closed periods identical")
    }
}
