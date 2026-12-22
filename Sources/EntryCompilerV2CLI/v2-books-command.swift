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

/// `ec_v2 equity`: equity per owner from `ec` and from V2, per closed quarter.
enum V2EquityBooksCommand: ParsedArgumentCommand {
    typealias Options = V2BooksOptions
    static let name = "equity"

    static func run(
        _ options: V2BooksOptions,
        invocation: ParsedInvocation
    ) async throws {
        let root = URL(fileURLWithPath: options.project).standardizedFileURL
        let result = try await EntryCompileDriver.compile(project: EntryCompilerProject(root: root))
        let settings = try EntryCompilerSettingsLoader.load(from: root, trace: false)
        let calendar = periodCalendar(timeZone: settings.entry.defaultTimezone)
        let books = try V2Books(result)
        guard let last = V2Comparison.closedPeriods(entries: result.linked, calendar: calendar).map(\.end).max() else {
            print("no closed periods")
            return
        }
        let reports = try V2EquityComparison.compare(
            books, result: result, settings: settings, calendar: calendar, through: last.addingTimeInterval(-1)
        )
        func f(_ value: Decimal) -> String {
            let text = "\(NSDecimalNumber(decimal: value).rounding(accordingToBehavior: NSDecimalNumberHandler(roundingMode: .plain, scale: 2, raiseOnExactness: false, raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false)))"
            return text.padding(toLength: 11, withPad: " ", startingAt: 0)
        }
        var same = 0
        var shown = 0
        for report in reports {
            guard report.differs else {
                same += 1
                continue
            }
            guard shown < options.limit else { continue }
            shown += 1
            print("\(report.label)            opening    in         out        profit     closing    (v2 recorded)")
            for owner in report.owners {
                let name = String(owner.name.suffix(22)).padding(toLength: 22, withPad: " ", startingAt: 0)
                print("  \(name) ec \(f(owner.ec.opening))\(f(owner.ec.contributions))\(f(owner.ec.drawings))\(f(owner.ec.profit))\(f(owner.ec.closing))")
                print("  \("".padding(toLength: 22, withPad: " ", startingAt: 0)) v2 \(f(owner.v2.opening))\(f(owner.v2.contributions))\(f(owner.v2.drawings))\(f(owner.v2.profit))\(f(owner.v2.closing))(\(f(owner.v2Direct).trimmingCharacters(in: .whitespaces)))")
            }
        }
        print("\(same) of \(reports.count) quarters identical per owner")
    }
}
