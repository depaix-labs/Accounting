import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// The example has one asset: 1200 with 20% residual over four years, from 1 April 2026: 20 a month.
    static var exampleDepreciationWriterFlow: TestFlow {
        TestFlow("accounting-example-depreciation-writer", tags: ["accounting", "example", "depreciation", "writer"]) {
            let timeZone = TimeZone(identifier: "Europe/Amsterdam")!

            @Sendable func plan(
                _ project: TemporaryProject,
                _ months: DepreciationMonths,
                _ mode: DepreciationWriteMode = .append,
                backup: Bool = false
            ) async throws -> DepreciationWritePlan {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = timeZone

                return try DepreciationWriter.plan(
                    try await project.compile(),
                    project: EntryCompilerProject(root: project.root),
                    months: months,
                    mode: mode,
                    tolerance: 0,
                    calendar: calendar,
                    backup: backup
                )
            }

            @Sendable func month(
                _ month: Int
            ) -> DepreciationMonths {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = timeZone
                return .month(calendar.date(from: DateComponents(year: 2026, month: month, day: 1))!)
            }

            @Sendable func text(
                _ project: TemporaryProject,
                _ path: String
            ) throws -> String {
                try String(contentsOf: project.root.appendingPathComponent(path), encoding: .utf8)
            }

            @Sendable func exists(
                _ project: TemporaryProject,
                _ path: String
            ) -> Bool {
                FileManager.default.fileExists(atPath: project.root.appendingPathComponent(path).path)
            }

            let april = "entries/2026/2/4/depreciation.ec"
            let may = "entries/2026/2/5/depreciation.ec"

            return [
                Step("a plan changes nothing until it is applied, and then only once") {
                    let project = try TemporaryProject(fixture: "accounting-example")
                    defer { project.remove() }

                    let first = try await plan(project, month(4))
                    try Expect.equal(first.months.map(\.label), ["2026-04"], "plan.month")
                    try Expect.equal(first.entryCount, 1, "plan.entries")
                    try Expect.contains(first.diff(relativeTo: project.root), "b/\(april)", "plan.diff-names-the-file")
                    try Expect.contains(first.diff(relativeTo: project.root), "debit = 20.00", "plan.diff-shows-the-amount")
                    try Expect.true(!exists(project, april), "plan.writes-nothing")

                    try first.apply()
                    let written = try text(project, april)
                    try Expect.contains(written, "date = 2026-04-30", "write.last-day-of-the-month")
                    try Expect.contains(written, "credit = 20.00", "write.credit")

                    try Expect.isEmpty(try await plan(project, month(4)).months, "write.nothing-left")
                    try Expect.equal(try text(project, april), written, "write.file-unchanged")
                },

                Step("replacing keeps every entry and its id") {
                    let project = try TemporaryProject(fixture: "accounting-example")
                    defer { project.remove() }

                    try await plan(project, month(4)).apply()
                    let written = try text(project, april)

                    // Correct already: there is nothing to replace.
                    try Expect.isEmpty(try await plan(project, month(4), .replace).months, "replace.correct-file")

                    // A wrong amount is replaced in full, not topped up.
                    let file = project.root.appendingPathComponent(april)
                    try written
                        .replacingOccurrences(of: "20.00", with: "5.00")
                        .write(to: file, atomically: true, encoding: .utf8)
                    try await plan(project, month(4), .replace, backup: true).apply()
                    try Expect.equal(try text(project, april), written, "replace.same-entry-same-id")
                    let archive = project.root.appendingPathComponent("archive/trash/2026/2/4")
                    let kept = try FileManager.default.contentsOfDirectory(at: archive, includingPropertiesForKeys: nil)
                    try Expect.equal(kept.count, 1, "backup.one-file")
                    try Expect.contains(try String(contentsOf: kept[0], encoding: .utf8), "debit = 5.00", "backup.old-version")
                    try Expect.isEmpty(try await plan(project, month(4)).months, "backup.does-not-count")

                    // An entry written by hand is never thrown away.
                    try (written + "\nentry {\n    id = 99001\n    date = 2026-04-02\n    sort regular\n    details { By hand }\n}\n")
                        .write(to: file, atomically: true, encoding: .utf8)
                    do {
                        _ = try await plan(project, month(4), .replace)
                        try Expect.true(false, "replace.handwritten-must-throw")
                    } catch DepreciationWriteError.handwritten(_, let ids) {
                        try Expect.equal(ids, [99001], "replace.handwritten-ids")
                    }
                },

                Step("replacing removes a month in which nothing is due any more") {
                    let project = try TemporaryProject(fixture: "accounting-example")
                    defer { project.remove() }

                    try await plan(project, .all).apply()
                    try Expect.true(exists(project, april), "stale.written")

                    // In use from July instead of April.
                    let asset = "config/entities/objects/usable/equipment.ec"
                    try text(project, asset)
                        .replacingOccurrences(
                            of: "commission_date { year = 2026; month = 4; day = 1 }",
                            with: "commission_date { year = 2026; month = 7; day = 1 }"
                        )
                        .write(to: project.root.appendingPathComponent(asset), atomically: true, encoding: .utf8)

                    try await plan(project, .all, .replace, backup: true).apply()
                    try Expect.true(!exists(project, april), "stale.april-removed")
                    try Expect.true(!exists(project, may), "stale.may-removed")

                    let archive = project.root.appendingPathComponent("archive/trash/2026/2/4")
                    let kept = try FileManager.default.contentsOfDirectory(at: archive, includingPropertiesForKeys: nil)
                    try Expect.equal(kept.count, 1, "stale.backup")
                },

                Step("all months get their own ids and are written together") {
                    let project = try TemporaryProject(fixture: "accounting-example")
                    defer { project.remove() }

                    let all = try await plan(project, .all)
                    try Expect.true(all.months.count > 1, "all.several-months")
                    try all.apply()

                    // Compiling again refuses duplicate ids.
                    try Expect.isEmpty(try await plan(project, .all).months, "all.complete")
                    try Expect.contains(try text(project, may), "date = 2026-05-31", "all.may")

                    do {
                        try "".write(to: project.root.appendingPathComponent(may), atomically: true, encoding: .utf8)
                        try "// kept\n".write(to: project.root.appendingPathComponent(april), atomically: true, encoding: .utf8)
                        _ = try await plan(project, .all, .create)
                        try Expect.true(false, "create.must-throw")
                    } catch DepreciationWriteError.fileExists {}
                },
            ]
        }
    }
}
