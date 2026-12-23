import Accounting
import AccountingCompiler
import AccountingV2Books
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// `AccountingV2` fed with the books as `ec` reads them must give the same statements in every
    /// closed period. Runs on every fixture, and on `EC_V2_PROJECT` when it names a project.
    static var v2BooksFlow: TestFlow {
        TestFlow("accounting-v2-books", tags: ["accounting", "v2"]) {
            Step("v2 gives the same balance sheet and income statement as ec, period by period") {
                let fixtures = try ["accounting-example", "equity-rollforward", "equity-reallocation", "opening-balances", "printing-plus"]
                    .map { try TemporaryProject(fixture: $0) }
                defer { fixtures.forEach { $0.remove() } }
                var roots = fixtures.map(\.root)
                if let extra = ProcessInfo.processInfo.environment["EC_V2_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let project = EntryCompilerProject(root: root)
                    let result = try await EntryCompileDriver.compile(project: project)
                    let settings = try EntryCompilerSettingsLoader.load(from: project, trace: false)
                    let calendar = periodCalendar(timeZone: settings.entry.defaultTimezone)
                    let books = try V2Books(result)
                    let periods = V2Comparison.closedPeriods(entries: result.linked, calendar: calendar)
                    let reports = try V2Comparison.compare(books, periods: periods, calendar: calendar)
                    let different = reports.filter { !$0.differences.isEmpty }
                    print("v2 \(root.lastPathComponent): \(periods.count) closed periods, \(different.count) different")
                    for report in different.prefix(3) {
                        print("  \(report.label): " + report.differences.prefix(4).map { "\($0.code) ec \($0.ec) v2 \($0.v2)" }.joined(separator: "; "))
                    }
                    try Expect.true(!periods.isEmpty, "v2.\(root.lastPathComponent).has-periods")
                    try Expect.equal(different.count, 0, "v2.\(root.lastPathComponent)")
                }
            }
        }
    }

    /// Equity per owner from V2 against `ec equity`'s effective view, on the fixtures with owners and on
    /// `EC_V2_PROJECT` when it names a project.
    static var v2EquityFlow: TestFlow {
        TestFlow("accounting-v2-equity", tags: ["accounting", "v2", "equity"]) {
            Step("v2 gives the same equity per owner as ec, period by period") {
                let fixtures = try ["equity-rollforward", "equity-reallocation", "opening-balances", "printing-plus"]
                    .map { try TemporaryProject(fixture: $0) }
                defer { fixtures.forEach { $0.remove() } }
                var roots = fixtures.map(\.root)
                if let extra = ProcessInfo.processInfo.environment["EC_V2_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let project = EntryCompilerProject(root: root)
                    let result = try await EntryCompileDriver.compile(project: project)
                    let settings = try EntryCompilerSettingsLoader.load(from: project, trace: false)
                    let calendar = periodCalendar(timeZone: settings.entry.defaultTimezone)
                    let books = try V2Books(result)
                    let periods = V2Comparison.closedPeriods(entries: result.linked, calendar: calendar)
                    print("v2 equity \(root.lastPathComponent)")
                    try Expect.true(books.ownership != nil, "v2.equity.\(root.lastPathComponent).has-owners")
                    // Equity per owner, against `ec equity`'s effective view.
                    guard let end = periods.map(\.end).max() else { continue }
                    // Months only where a share changes within a quarter; each period costs `ec` a backsolve.
                    let months = root.lastPathComponent.hasPrefix("accounting-equity-reallocation")
                    for kind in months ? [PeriodKind.month, .quarter] : [.quarter] {
                        let equity = try V2EquityComparison.compare(
                            books, result: result, settings: settings, calendar: calendar,
                            kind: kind, through: end.addingTimeInterval(-1)
                        )
                        let off = equity.filter(\.differs)
                        print("  equity per \(kind): \(equity.count) periods, \(off.count) different")
                        for report in off.prefix(2) {
                            print("    \(report.label): " + report.owners.map { "\($0.name) ec \($0.ec.closing) v2 \($0.v2.closing)" }.joined(separator: "; "))
                        }
                        try Expect.true(!equity.isEmpty, "v2.equity.\(root.lastPathComponent).\(kind).has-periods")
                        try Expect.equal(off.count, 0, "v2.equity.\(root.lastPathComponent).\(kind)")
                    }
                }
            }
        }
    }
}
