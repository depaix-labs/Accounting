import Accounting
import AccountingCompiler
import AccountingParsers
import Foundation
import Position
import IO
import Primitives
import Readers
import TestFlows

extension AccountingTestFlowsSuite {
    static var accountingInputIntegrityFlow: TestFlow {
        TestFlow("accounting-input-integrity", tags: ["accounting", "lexing", "numeric"]) {
            Step("malformed numeric lexemes never produce zero-valued numbers") {
                for raw in ["1.2.3", "12..4", "123.", String(repeating: "9", count: 39)] {
                    let result = ECTokenizer.tokenize(raw, flavor: .entries)
                    try Expect.equal(result.hasErrors, true, "reject numeric lexeme: \(raw)")
                    try Expect.equal(result.diagnostics.first?.kind, .invalidNumberLiteral, "typed numeric diagnostic")
                    try Expect.equal(result.tokens.contains(.number(0)), false, "no substituted zero")
                }
                let result = ECTokenizer.tokenize("123.45", flavor: .entries)
                try Expect.equal(result.hasErrors, false, "valid numeric literal")
                try Expect.equal(result.tokens.first, .number(Decimal(string: "123.45")!), "exact numeric value")
            }
            Step("unicode numeric rejection advances to EOF") {
                let result = ECTokenizer.tokenize("١٢٣", flavor: .entries)
                try Expect.equal(result.hasErrors, true, "non-ASCII decimal digits are rejected")
                try Expect.equal(result.tokens.last, .eof, "lexer made forward progress")
                try Expect.equal(result.diagnostics.first?.kind, .invalidNumberLiteral, "typed invalid literal")
            }
            Step("exact integer conversion rejects fractional and oversized values") {
                try Expect.equal(try IntegrityText.entries("id = 42").first?.id, 42, "whole number")
                for number in ["1.5", "9223372036854775808"] {
                    try Expect.throwsError("fractional or oversized Int rejected: \(number)") {
                        _ = try IntegrityText.entries("id = \(number)")
                    }
                }
            }
            Step("entry dates are mandatory and never taken from the system clock") {
                try Expect.throwsError("entry without date must fail") {
                    _ = try IntegrityText.read("entry { id = 1; details { Fixture } }")
                }
                try Expect.equal(try IntegrityText.entries().count, 1, "dated entry parses")
                try Expect.throwsError("duplicate entry dates must fail") {
                    _ = try IntegrityText.entries("date = 2024-03-01")
                }
            }
            Step("entry loaders preserve canonical file order across concurrency") {
                try await verifyEntryLoaderOrder()
            }
            Step("EC source reader rejects invalid UTF-8 without fallback decoding") {
                try verifyECSourceDecoding()
            }
            Step("date blocks reject calendar normalization") {
                try Expect.throwsError("February 31 rejected") {
                    _ = try IntegrityText.read("entry { id = 1; date = { year = 2025; month = 2; day = 31 }; details { x } }")
                }
                _ = try IntegrityText.read("entry { id = 1; date = { year = 2024; month = 2; day = 29 }; details { x } }")
                try Expect.throwsError("impossible date literal rejected") {
                    _ = try IntegrityText.read("entry { id = 1; date = 2025-02-31; details { x } }")
                }
            }
            Step("shared date finalization retains both literal orders and year boundaries") {
                try Expect.equal(
                    try IntegrityText.date("2024-02-29"),
                    try IntegrityText.date("29-02-2024"),
                    "ISO and day-first forms resolve identically"
                )
                for invalid in ["2025-02-29", "2024-04-31", "2024-13-01", "2024-00-10"] {
                    try Expect.throwsError("invalid date literal: \(invalid)") { _ = try IntegrityText.date(invalid) }
                }
            }
            Step("shared date reader maintains block and literal forms") {
                try Expect.equal(
                    try IntegrityText.date("{ year = 2024; month = 2; day = 29 }"),
                    try IntegrityText.date("2024-02-29"),
                    "shared date reader"
                )
                try Expect.throwsError("incomplete date block") {
                    _ = try IntegrityText.date("{ year = 2024; month = 2 }")
                }
                try Expect.equal(
                    try IntegrityText.date("{ year = 2024; month = february; day = 29 }"),
                    try IntegrityText.date("2024-02-29"),
                    "month names are English, whatever the machine's language"
                )
            }

            Step("path-inferred date completes through Primitives") {
                try verifyDateCompletion()
            }
        }
    }

    private static func verifyEntryLoaderOrder() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "accounting-loader-order-\(UUID().uuidString)", isDirectory: true
        )
        let directory = root.appendingPathComponent("entries", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        // Write in reverse lexical order; the loader must not depend on creation order.
        for (name, id) in [("z.ec", 92), ("a.ec", 91)] {
            let url = directory.appendingPathComponent(name)
            try "entry { id = \(id); date = 2024-02-29; details { Fixture } }".write(
                to: url, atomically: true, encoding: .utf8
            )
        }
        let project = EntryCompilerProject(root: root)
        let settings = try ECModelFixtures.parseSettings()
        let sequential = try loadEntriesSynchronously(from: project, settings: settings)
        let concurrent = try await EntryCompilerEntriesLoader.load(
            from: project, settings: settings, trace: false
        )
        try Expect.equal(sequential.compactMap(\.id), [91, 92], "sync lexical order")
        try Expect.equal(concurrent.compactMap(\.id), [91, 92], "async lexical order")
    }

    private static func loadEntriesSynchronously(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings
    ) throws -> [Entry] {
        try EntryCompilerEntriesLoader.load(
            from: project, settings: settings, trace: false
        )
    }

    private static func verifyECSourceDecoding() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "accounting-source-decoding-\(UUID().uuidString)", isDirectory: true
        )
        let directory = root.appendingPathComponent("entries", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let file = directory.appendingPathComponent("invalid.ec")
        try Data([0xC3, 0x28]).write(to: file)
        let project = EntryCompilerProject(root: root)
        let settings = try ECModelFixtures.parseSettings()
        do {
            _ = try loadEntriesSynchronously(from: project, settings: settings)
            try Expect.true(false, "invalid UTF-8 must fail before lexing")
        } catch let error as TextReadError {
            switch error {
            case .undecodable(let url, let attempted):
                try Expect.equal(
                    FileSystem.default.resolve(url),
                    FileSystem.default.resolve(file),
                    "decode error identifies the same filesystem-resolved source file"
                )
                try Expect.equal(attempted.count, 1, "decode policy uses only one encoding")
            default:
                try Expect.true(false, "expected an undecodable-text error")
            }
        }
    }

    private static func verifyDateCompletion() throws {
        let timezone = TimeZone(secondsFromGMT: 0)!
        let leap = try DateCompletionContext(year: 2024, month: 2, timezone: timezone)
        let spec = try JSONDecoder().decode(
            Accounting.DateSpecification.self, from: Data(#"{"infer":29}"#.utf8)
        )
        let encoded = try JSONEncoder().encode(spec)
        try Expect.equal(
            String(decoding: encoded, as: UTF8.self),
            #"{"infer":29}"#,
            "Accounting preserves its established flat date JSON"
        )
        try Expect.equal(
            try JSONDecoder().decode(Primitives.DateSpecification.self, from: encoded),
            spec,
            "Accounting and Primitives share one date type and codec"
        )
        switch try spec.resolved(using: leap) {
        case .absolute(let date):
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timezone
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            try Expect.equal(parts.year, 2024, "inferred leap year")
            try Expect.equal(parts.month, 2, "inferred month")
            try Expect.equal(parts.day, 29, "inferred day")
        case .infer:
            try Expect.true(false, "resolution must eliminate inference")
        }
        let (year, quarter, month) = try inferYearQuarterMonth(
            from: "/ledger/entries/2024/1/2/main.ec"
        )
        try Expect.equal(year, 2024, "path year")
        try Expect.equal(quarter, 1, "path quarter")
        try Expect.equal(month, 2, "path month")
        try Expect.throwsError("path quarter must agree with month") {
            _ = try inferYearQuarterMonth(from: "/ledger/entries/2024/1/5/main.ec")
        }
        let period = try EntrySourcePeriod(
            pathComponents: ["ledger", "entries", "2024", "1", "2", "main.ec"]
        )
        try Expect.equal(period.year, 2024, "typed source year")
        try Expect.equal(period.quarter, 1, "typed source quarter")
        try Expect.equal(period.month, 2, "typed source month")
        try Expect.equal(
            try spec.resolved(using: period, timezone: timezone),
            try spec.resolved(using: leap),
            "source period delegates completion to Primitives"
        )
        try Expect.throwsError("typed source period validates quarter and month") {
            _ = try EntrySourcePeriod(year: 2024, quarter: 1, month: 5)
        }
        try Expect.throwsError("typed path rejects invalid year") {
            _ = try EntrySourcePeriod(pathComponents: ["entries", "nope", "1", "2", "main.ec"])
        }
        let nonLeap = try DateCompletionContext(year: 2025, month: 2, timezone: timezone)
        try Expect.throwsError("inferred leap day invalid for 2025") {
            _ = try spec.resolved(using: nonLeap)
        }
        let day31 = try JSONDecoder().decode(
            Accounting.DateSpecification.self, from: Data(#"{"infer":31}"#.utf8)
        )
        try Expect.throwsError("February 31 cannot roll into March") {
            _ = try day31.resolved(using: leap)
        }
    }
}

private enum IntegrityText {
    static func read(_ source: String) throws -> [Entry] {
        try ECEntriesReader(timeZone: TimeZone(secondsFromGMT: 0)!).read(source)
    }

    /// One entry with a date and details, plus `extra`.
    static func entries(_ extra: String = "") throws -> [Entry] {
        try read("entry {\n id = 1\n date = 2024-02-29\n details { Fixture }\n \(extra.hasPrefix("id") ? "" : extra)\n}\n"
            .replacingOccurrences(of: "id = 1\n", with: extra.hasPrefix("id") ? extra + "\n" : "id = 1\n"))
    }

    static func date(_ written: String) throws -> Date {
        guard case .absolute(let date) = try read("entry { id = 1; date = \(written); details { x } }").first?.date else {
            throw ParserError.invalid("no date", at: Position(uncheckedFile: nil, line: 1, column: 1))
        }
        return date
    }
}
