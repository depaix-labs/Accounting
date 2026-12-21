import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var compilerProjectModelFlow: TestFlow {
        TestFlow(
            "compiler-project-model",
            tags: [
                "compiler",
                "project",
                "filesystem",
            ]
        ) {
            Step("every path of a project comes from its layout") {
                let project = EntryCompilerProject(
                    root: URL(fileURLWithPath: "/tmp/books", isDirectory: true)
                )
                let april = try EntrySourcePeriod(year: 2026, quarter: 2, month: 4)

                try Expect.equal(
                    [
                        project.url(ProjectLayout.settings),
                        project.url(ProjectLayout.entities),
                        project.url(ProjectLayout.chart("rgs", version: ChartVersion(major: 3, minor: 8))),
                        project.url(ProjectLayout.entries),
                        project.url(ProjectLayout.transactions),
                        project.url(ProjectLayout.documents),
                        project.url(ProjectLayout.statement("2026Q3-vat.pdf")),
                        project.url(try ProjectLayout.entry("depreciation", in: april)),
                        project.url(try ProjectLayout.entry("depreciation", in: april, archived: true)),
                    ].map(\.path),
                    [
                        "/tmp/books/config/settings.ec",
                        "/tmp/books/config/entities",
                        "/tmp/books/config/resources/rgs/v3_8.json",
                        "/tmp/books/entries",
                        "/tmp/books/transactions",
                        "/tmp/books/documents",
                        "/tmp/books/statements/2026Q3-vat.pdf",
                        "/tmp/books/entries/2026/2/4/depreciation.ec",
                        "/tmp/books/archive/trash/2026/2/4/depreciation.ec",
                    ],
                    "layout"
                )
            }

            Step("a period comes from the date in the project's time zone") {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!

                // Midnight in Amsterdam is still 31 March in UTC.
                let date = calendar.date(from: DateComponents(year: 2026, month: 4, day: 1))!
                let period = try EntrySourcePeriod(containing: date, calendar: calendar)
                try Expect.equal([period.year, period.quarter, period.month], [2026, 2, 4], "period.local")
            }

            Step("findRoot climbs to entries/config root shape") {
                let fileManager = FileManager.default
                let root = fileManager.temporaryDirectory
                    .appendingPathComponent(
                        "accounting-testflows-\(UUID().uuidString)",
                        isDirectory: true
                    )

                let nested = root
                    .appendingPathComponent(
                        "a/b/c",
                        isDirectory: true
                    )

                defer {
                    try? fileManager.removeItem(
                        at: root
                    )
                }

                try fileManager.createDirectory(
                    at: root.appendingPathComponent(
                        "entries",
                        isDirectory: true
                    ),
                    withIntermediateDirectories: true
                )

                try fileManager.createDirectory(
                    at: nested,
                    withIntermediateDirectories: true
                )

                let found = EntryCompilerProject.findRoot(
                    startingAt: nested
                )

                try Expect.equal(
                    found?.path,
                    root.standardizedFileURL.path,
                    "compiler-project-model.find-root"
                )
            }
        }
    }
}
