import Accounting
import AccountingCompiler
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    static var changesFlow: TestFlow {
        TestFlow("accounting-changes", tags: ["accounting", "changes"]) {
            let discrepancy = """
            change {
                id = 1
                date = 2026-05-01
                kind = discrepancy
                details { The ledger misses April. }
                entries { ref 9950 }
                entities { ref demo_equipment#camera }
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
                resolves { ref 1 }
            }
            """

            @Sendable func compile(
                _ sources: String...
            ) async throws -> [LinkedChange] {
                let project = try TemporaryProject(fixture: "accounting-example")
                defer { project.remove() }

                let folder = project.root.appendingPathComponent("changes")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for (index, source) in sources.enumerated() {
                    try source.write(to: folder.appendingPathComponent("\(index).ec"), atomically: true, encoding: .utf8)
                }
                return try await project.compile().changes
            }

            @Sendable func refuses(
                _ sources: String...,
                message: String
            ) async throws {
                do {
                    _ = try await compile(sources.joined(separator: "\n"))
                } catch {
                    try Expect.contains("\(error) \(error.localizedDescription)", message, "refuses.\(message)")
                    return
                }
                try Expect.true(false, "refuses.\(message)")
            }

            return [
                Step("a project without changes/ has none") {
                    let project = try TemporaryProject(fixture: "accounting-example")
                    defer { project.remove() }
                    try Expect.isEmpty(try await project.compile().changes, "none")
                },

                Step("a discrepancy is open until a change resolves it") {
                    let before = try await compile(discrepancy)
                    try Expect.equal(before.map(\.isOpen), [true], "open.before")

                    let changes = try await compile(correction, decision, discrepancy)
                    try Expect.equal(changes.map(\.id), [1, 2, 3], "open.by-date")
                    try Expect.equal(changes.map(\.isOpen), [false, false, false], "open.after")
                    try Expect.equal(changes[0].resolvedBy, [3], "open.resolved-by")
                    try Expect.equal(
                        changes[0].entities.map { $0.identifier(displaying: .fullchain) },
                        ["objects.usable.demo_equipment#camera"],
                        "open.entity"
                    )
                    try Expect.equal(changes[2].entries, [9950, 9901], "open.two-entries")

                    let text = ChangesPrinter.renderText(changes, timeZone: TimeZone(identifier: "Europe/Amsterdam")!)
                    try Expect.contains(text, "3  2026-05-03  correction\n    April was added.\n    It had been left out.", "print.details")
                    try Expect.contains(text, "resolved by: 3", "print.resolved-by")
                },

                Step("a reference that doesn't hold stops the compile") {
                    try await refuses(discrepancy.replacingOccurrences(of: "9950", with: "888888"), message: "no entry 888888")
                    try await refuses(discrepancy.replacingOccurrences(of: "#camera", with: "#nothing"), message: "nothing")
                    try await refuses(discrepancy, decision, correction.replacingOccurrences(of: "7901", with: "888888"), message: "no transaction 888888")
                    try await refuses(discrepancy, correction, message: "no change 2")
                    try await refuses(discrepancy, discrepancy, message: "defined twice")
                    try await refuses(
                        discrepancy, decision, correction.replacingOccurrences(of: "follows { ref 2 }", with: "follows { ref 1 }"),
                        message: "1 isn't one"
                    )
                    try await refuses(
                        discrepancy, decision, correction.replacingOccurrences(of: "resolves { ref 1 }", with: "resolves { ref 2 }"),
                        message: "2 isn't one"
                    )
                    try await refuses(
                        discrepancy, decision, correction.replacingOccurrences(of: "2026-05-03", with: "2026-04-01"),
                        message: "is later"
                    )
                },

                Step("a record says what it is and why") {
                    try await refuses(decision.replacingOccurrences(of: "kind = decision", with: "kind = idea"), message: "decision, correction, discrepancy")
                    try await refuses(decision.replacingOccurrences(of: "details { A start on the first of the month counts in full. }", with: "details { }"), message: "say why")
                    try await refuses(decision.replacingOccurrences(of: "kind = decision", with: "kind = decision effect { }"), message: "effect")
                },
            ]
        }
    }
}
