import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var recordsFlow: TestFlow {
        TestFlow("accounting-records", tags: ["accounting", "changes", "issues"]) {
            let issue = """
            issue {
                id = 1
                date = 2026-05-01
                kind = discrepancy
                details { The ledger misses April. }
                entries { ref 9950 }
                entities { ref demo_equipment#camera }
            }
            """
            let question = """
            issue {
                id = 2
                date = 2026-05-04
                kind = question
                details { Was the return filed before this? }
                changes { ref 3 }
            }
            """
            let decision = """
            change {
                id = 2
                date = 2026-05-02
                kind = decision
                details { A start on the first of the month counts in full. }
            }
            """
            let correction = """
            change {
                id = 3
                date = 2026-05-03
                kind = correction
                details {
                    April was added.
                    It had been left out.
                }
                entries { ref 9950, 9901 }
                transactions { ref 7901 }
                follows { ref 2 }
                resolves { issue 1 }
            }
            """

            @Sendable func compile(
                changes: String...,
                issues: String...
            ) async throws -> EntryCompileDriver.Result {
                let project = try TemporaryProject(fixture: "accounting-example")
                defer { project.remove() }

                for (name, sources) in [("changes", changes), ("issues", issues)] where !sources.isEmpty {
                    let folder = project.root.appendingPathComponent(name)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    for (index, source) in sources.enumerated() {
                        try source.write(to: folder.appendingPathComponent("\(index).ec"), atomically: true, encoding: .utf8)
                    }
                }
                return try await project.compile()
            }

            @Sendable func refuses(
                changes: String...,
                issues: String...,
                message: String
            ) async throws {
                do {
                    _ = try await compile(
                        changes: changes.joined(separator: "\n"),
                        issues: issues.joined(separator: "\n")
                    )
                } catch {
                    try Expect.contains("\(error) \(error.localizedDescription)", message, "refuses.\(message)")
                    return
                }
                try Expect.true(false, "refuses.\(message)")
            }

            return [
                Step("a project without the folders has no records") {
                    let result = try await compile()
                    try Expect.isEmpty(result.changes, "none.changes")
                    try Expect.isEmpty(result.issues, "none.issues")
                },

                Step("an issue is open until a change resolves it") {
                    let before = try await compile(issues: issue)
                    try Expect.equal(before.issues.map(\.isOpen), [true], "open.before")

                    let after = try await compile(changes: correction, decision, issues: question, issue)
                    try Expect.equal(after.changes.map(\.id), [2, 3], "open.changes-by-date")
                    try Expect.equal(after.issues.map(\.id), [1, 2], "open.issues-by-date")
                    try Expect.equal(after.issues.map(\.isOpen), [false, true], "open.after")
                    try Expect.equal(after.issues[0].resolvedBy, [3], "open.resolved-by")
                    try Expect.equal(after.issues[1].changes, [3], "open.about-a-change")
                    try Expect.equal(
                        after.issues[0].entities.map { $0.identifier(displaying: .fullchain) },
                        ["objects.usable.demo_equipment#camera"],
                        "open.entity"
                    )
                    try Expect.equal(after.changes[1].entries, [9950, 9901], "open.two-entries")

                    let zone = TimeZone(identifier: "Europe/Amsterdam")!
                    let changes = ChangesPrinter.renderText(after.changes, timeZone: zone)
                    try Expect.contains(changes, "3  2026-05-03  correction\n    April was added.\n    It had been left out.", "print.details")
                    try Expect.contains(changes, "resolves issues: 1", "print.resolves")

                    let issues = IssuesPrinter.renderText(after.issues, timeZone: zone)
                    try Expect.contains(issues, "1  2026-05-01  discrepancy (resolved)", "print.resolved")
                    try Expect.contains(issues, "resolved by changes: 3", "print.resolved-by")
                    try Expect.contains(issues, "2  2026-05-04  question (open)", "print.open")
                },

                Step("a reference that doesn't hold stops the compile") {
                    try await refuses(issues: issue.replacingOccurrences(of: "9950", with: "888888"), message: "no entry 888888")
                    try await refuses(issues: issue.replacingOccurrences(of: "#camera", with: "#nothing"), message: "nothing")
                    try await refuses(issues: issue, issue, message: "issue 1 is defined twice")
                    try await refuses(issues: question, message: "no change 3")
                    try await refuses(changes: decision, decision, message: "change 2 is defined twice")
                    try await refuses(changes: decision, correction, message: "no issue 1")
                    try await refuses(changes: correction, issues: issue, message: "no change 2")
                    try await refuses(
                        changes: decision, correction.replacingOccurrences(of: "7901", with: "888888"), issues: issue,
                        message: "no transaction 888888"
                    )
                    try await refuses(
                        changes: decision.replacingOccurrences(of: "kind = decision", with: "kind = correction"), correction, issues: issue,
                        message: "2 isn't one"
                    )
                    try await refuses(
                        changes: decision.replacingOccurrences(of: "2026-05-02", with: "2026-05-09"), correction, issues: issue,
                        message: "the change 2, which is later"
                    )
                    try await refuses(
                        changes: decision, correction, issues: issue.replacingOccurrences(of: "2026-05-01", with: "2026-05-09"),
                        message: "the issue 1, which is later"
                    )
                },

                Step("a record says what it is and why") {
                    try await refuses(changes: decision.replacingOccurrences(of: "kind = decision", with: "kind = discrepancy"), message: "Expected decision, correction,")
                    try await refuses(issues: issue.replacingOccurrences(of: "kind = discrepancy", with: "kind = decision"), message: "Expected discrepancy, question, missing,")
                    try await refuses(issues: issue.replacingOccurrences(of: "details { The ledger misses April. }", with: "details { }"), message: "An issue needs details")
                    try await refuses(changes: decision.replacingOccurrences(of: "kind = decision", with: "kind = decision effect { }"), message: "effect")
                    try await refuses(issues: issue.replacingOccurrences(of: "kind = discrepancy", with: "kind = discrepancy; status = open"), message: "status")
                },
            ]
        }
    }
}
