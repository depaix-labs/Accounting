import Accounting
import AccountingCompiler
import AccountingParsers
import Foundation
import TestFlows

/// The old parser and `ECGrammar` side by side: both must read every entry the same, or refuse the
/// same files. Runs on the example fixture, and on `EC_PARITY_PROJECT` when it names a project.
enum ParserParity {
    struct Difference: CustomStringConvertible {
        let file: String
        let what: String
        var description: String { "\(file): \(what)" }
    }

    static func old(_ source: String, file: String, timeZone: TimeZone) throws -> [Entry] {
        var lexer = EntryCompilerLexer(source: source, flavor: .entries)
        let prepared = try lexer.prepareTokenStream(filePath: file)
        return try EntryCompilerEntriesParser(
            tokens: prepared.tokens,
            defaultTimeZone: timeZone,
            fileURL: URL(fileURLWithPath: file),
            lineMap: prepared.lineMap,
            spanMap: prepared.spanMap
        ).parseEntries()
    }

    static func compare(project root: URL) throws -> (files: Int, entries: Int, differences: [Difference]) {
        let project = EntryCompilerProject(root: root)
        let settings = try EntryCompilerSettingsLoader.load(from: project, trace: false)
        let timeZone = settings.entry.defaultTimezone
        let reader = ECEntriesReader(timeZone: timeZone)
        var differences: [Difference] = []
        var files = 0
        var count = 0

        for url in try project.ecFileURLs(at: project.url(ProjectLayout.entries)) {
            files += 1
            let source = try project.readECSource(at: url)
            let name = url.path.replacingOccurrences(of: root.path + "/", with: "")
            let before = Result { try old(source, file: url.path, timeZone: timeZone) }
            let after = Result { try reader.read(source, filePath: url.path) }

            switch (before, after) {
            case (.success(let old), .success(let new)):
                count += old.count
                guard old.count == new.count else {
                    differences.append(.init(file: name, what: "\(old.count) entries, now \(new.count)"))
                    continue
                }
                for (a, b) in zip(old, new) where a != b {
                    differences.append(.init(file: name, what: "entry \(a.id.map(String.init) ?? "?"): \(diff(a, b))"))
                }
            case (.failure, .failure):
                continue
            case (.failure(let error), .success):
                differences.append(.init(file: name, what: "only the old parser refuses: \(error)"))
            case (.success, .failure(let error)):
                differences.append(.init(file: name, what: "only the new parser refuses: \(error)"))
            }
        }
        return (files, count, differences)
    }

    /// The first field that differs, both ways.
    static func diff(_ a: Entry, _ b: Entry) -> String {
        let fields: [(String, String, String)] = [
            ("location", "\(String(describing: a.location))", "\(String(describing: b.location))"),
            ("date", "\(a.date)", "\(b.date)"),
            ("details", "\(String(describing: a.details))", "\(String(describing: b.details))"),
            ("metadata", "\(a.metadata.sorted { $0.key < $1.key })", "\(b.metadata.sorted { $0.key < $1.key })"),
            ("lines", "\(a.lines)", "\(b.lines)"),
            ("history", "\(String(describing: a.history))", "\(String(describing: b.history))"),
            ("vat", "\(String(describing: a.vat))", "\(String(describing: b.vat))"),
            ("mistake", "\(String(describing: a.mistake))", "\(String(describing: b.mistake))"),
            ("select", "\(String(describing: a.select))", "\(String(describing: b.select))"),
            ("references", "\(a.transactionReferences)", "\(b.transactionReferences)"),
        ]
        for (name, old, new) in fields where old != new {
            return "\(name)\n    old \(old.prefix(400))\n    new \(new.prefix(400))"
        }
        return "a field outside the comparison (id, sort, timezone)"
    }
}

extension AccountingTestFlowsSuite {
    static var parserParityFlow: TestFlow {
        TestFlow("accounting-parser-parity", tags: ["accounting", "parser"]) {
            Step("the grammar reads every entry like the old parser") {
                var roots = [URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Fixtures/accounting-example")]
                if let extra = ProcessInfo.processInfo.environment["EC_PARITY_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let (files, entries, differences) = try ParserParity.compare(project: root)
                    print("parity \(root.lastPathComponent): \(files) files, \(entries) entries, \(differences.count) differences")
                    for difference in differences.prefix(25) { print("  " + difference.description) }
                    try Expect.equal(differences.count, 0, "parity.\(root.lastPathComponent)")
                }
            }
        }
    }
}
