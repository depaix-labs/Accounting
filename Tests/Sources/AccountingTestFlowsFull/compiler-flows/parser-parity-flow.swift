import Accounting
import AccountingCompiler
import AccountingParsers
import Foundation
import Position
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

    static func oldEntities(_ source: String, file: URL, timeZone: TimeZone) throws -> [EntityDef] {
        var lexer = EntryCompilerLexer(source: source, flavor: .entities)
        let prepared = try lexer.prepareTokenStream(filePath: file.path)
        return try EntryCompilerEntitiesFileParser(
            tokens: prepared.tokens,
            defaultTZ: timeZone,
            fileURL: file,
            lineMap: prepared.lineMap,
            spanMap: prepared.spanMap
        ).parseEntitiesFile()
    }

    /// Entities as JSON without their location, which only the new reader keeps.
    static func json(_ entities: [EntityDef]) throws -> [String] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try entities.map { entity in
            var entity = entity
            entity.location = nil
            return String(decoding: try encoder.encode(entity), as: UTF8.self)
        }
    }

    static func compareEntities(project root: URL) throws -> (files: Int, entities: Int, differences: [Difference]) {
        let project = EntryCompilerProject(root: root)
        let settings = try EntryCompilerSettingsLoader.load(from: project, trace: false)
        let timeZone = settings.entry.defaultTimezone
        let reader = ECEntitiesReader(timeZone: timeZone)
        var differences: [Difference] = []
        var files = 0
        var count = 0

        for url in try project.ecFileURLs(at: project.url(ProjectLayout.entities)) {
            files += 1
            let source = try project.readECSource(at: url)
            let name = url.path.replacingOccurrences(of: root.path + "/", with: "")
            let before = Result { try json(oldEntities(source, file: url, timeZone: timeZone)) }
            let after = Result { try json(reader.read(source, file: url)) }

            switch (before, after) {
            case (.success(let old), .success(let new)):
                count += old.count
                guard old.count == new.count else {
                    differences.append(.init(file: name, what: "\(old.count) entities, now \(new.count)"))
                    continue
                }
                for (a, b) in zip(old, new) where a != b {
                    let start = zip(a, b).prefix { $0 == $1 }.count
                    differences.append(.init(
                        file: name,
                        what: "\n    old …\(a.dropFirst(max(0, start - 60)).prefix(300))\n    new …\(b.dropFirst(max(0, start - 60)).prefix(300))"
                    ))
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

    static func compareTransactions(project root: URL) throws -> (files: Int, transactions: Int, differences: [Difference]) {
        let project = EntryCompilerProject(root: root)
        let settings = try EntryCompilerSettingsLoader.load(from: project, trace: false)
        let reader = ECTransactionsReader(timeZone: settings.entry.defaultTimezone)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var differences: [Difference] = []
        var files = 0
        var count = 0

        for url in try project.ecFileURLs(at: project.url(ProjectLayout.transactions)) {
            files += 1
            let source = try project.readECSource(at: url)
            let name = url.path.replacingOccurrences(of: root.path + "/", with: "")
            let before = Result { () throws -> [String] in
                var lexer = EntryCompilerLexer(source: source, flavor: .transactions)
                let prepared = try lexer.prepareTokenStream(filePath: url.path)
                return try EntryCompilerTransactionsFileParser(
                    core: .init(tokens: prepared.tokens, filePath: url.path, lineMap: prepared.lineMap, spanMap: prepared.spanMap),
                    fileURL: url
                ).parseTransactionsFile().map { String(decoding: try encoder.encode($0), as: UTF8.self) }
            }
            let after = Result { try reader.read(source, filePath: url.path).map { String(decoding: try encoder.encode($0), as: UTF8.self) } }

            switch (before, after) {
            case (.success(let old), .success(let new)):
                count += old.count
                if old != new { differences.append(.init(file: name, what: "\n    old \(old)\n    new \(new)")) }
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

    /// Old lexer and `ECTokenizer` over every `.ec` file of a project: tokens, places, ranges.
    static func compareTokens(project root: URL) throws -> (files: Int, tokens: Int, differences: [Difference]) {
        let project = EntryCompilerProject(root: root)
        var folders: [(URL, EntryCompilerLexingFlavor)] = [
            (project.url(ProjectLayout.entries), .entries),
            (project.url(ProjectLayout.entities), .entities),
        ]
        for (layout, flavor) in [(ProjectLayout.transactions, EntryCompilerLexingFlavor.transactions), (ProjectLayout.documents, .documents)]
        where project.contains(layout) {
            folders.append((project.url(layout), flavor))
        }
        var files = try folders.flatMap { folder, flavor in try project.ecFileURLs(at: folder).map { ($0, flavor) } }
        files.append((root.appendingPathComponent("config/settings.ec"), .settings))

        var differences: [Difference] = []
        var count = 0
        for (url, flavor) in files {
            let source = try project.readECSource(at: url)
            let name = url.path.replacingOccurrences(of: root.path + "/", with: "")
            var lexer = EntryCompilerLexer(source: source, flavor: flavor)
            var old: [(EntryCompilerToken, PositionSpan, Range<Int>)] = []
            while true {
                let token = lexer.nextToken()
                old.append((token, lexer.lastTokenSpan!, lexer.lastTokenScalarRange!))
                if token == .eof { break }
            }
            let new = ECTokenizer.tokenize(source, flavor: flavor)
            count += old.count
            if lexer.diagnostics.map(\.message) != new.diagnostics.map(\.message) {
                differences.append(.init(file: name, what: "diagnostics \(lexer.diagnostics) vs \(new.diagnostics)"))
            }
            let pairs = Array(zip(old, zip(new.tokens, zip(new.spans, new.scalarRanges))))
            if let first = pairs.firstIndex(where: { a, b in
                a.0 != b.0 || a.1 != b.1.0 || (a.0 != .eof && a.2 != b.1.1)
            }) {
                let (a, b) = pairs[first]
                differences.append(.init(file: name, what: "token \(first): old \(a.0) \(a.1) \(a.2), new \(b.0) \(b.1.0) \(b.1.1)"))
            } else if old.count != new.tokens.count {
                differences.append(.init(file: name, what: "\(old.count) tokens, now \(new.tokens.count)"))
            }
        }
        return (files.count, count, differences)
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
            Step("the editor's tokens come out the same from the grammar") {
                var roots = [URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Fixtures/accounting-example")]
                if let extra = ProcessInfo.processInfo.environment["EC_PARITY_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let (files, tokens, differences) = try ParserParity.compareTokens(project: root)
                    print("parity tokens \(root.lastPathComponent): \(files) files, \(tokens) tokens, \(differences.count) differences")
                    for difference in differences.prefix(15) { print("  " + difference.description) }
                    try Expect.equal(differences.count, 0, "parity.tokens.\(root.lastPathComponent)")
                }
            }
            Step("the grammar reads every entity like the old parser") {
                var roots = [URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Fixtures/accounting-example")]
                if let extra = ProcessInfo.processInfo.environment["EC_PARITY_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let (files, entities, differences) = try ParserParity.compareEntities(project: root)
                    print("parity entities \(root.lastPathComponent): \(files) files, \(entities) entities, \(differences.count) differences")
                    for difference in differences.prefix(25) { print("  " + difference.description) }
                    try Expect.equal(differences.count, 0, "parity.entities.\(root.lastPathComponent)")
                }
            }
            Step("the grammar reads every transaction like the old parser") {
                var roots = [URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Fixtures/accounting-example")]
                if let extra = ProcessInfo.processInfo.environment["EC_PARITY_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let (files, transactions, differences) = try ParserParity.compareTransactions(project: root)
                    print("parity transactions \(root.lastPathComponent): \(files) files, \(transactions) transactions, \(differences.count) differences")
                    for difference in differences.prefix(10) { print("  " + difference.description) }
                    try Expect.equal(differences.count, 0, "parity.transactions.\(root.lastPathComponent)")
                }
            }
            Step("the grammar reads the settings like the old parser") {
                var roots = [URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Fixtures/accounting-example")]
                if let extra = ProcessInfo.processInfo.environment["EC_PARITY_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                for root in roots {
                    let url = root.appendingPathComponent("config/settings.ec")
                    let source = try EntryCompilerProject(root: root).readECSource(at: url)
                    var lexer = EntryCompilerLexer(source: source, flavor: .settings)
                    let prepared = try lexer.prepareTokenStream(filePath: url.path)
                    let old = try EntryCompilerSettingsParser(
                        tokens: prepared.tokens, fileURL: url, lineMap: prepared.lineMap, spanMap: prepared.spanMap
                    ).parseSettingsBlock()
                    let new = try ECSettingsReader().read(source, filePath: url.path)
                    let (a, b) = (String(decoding: try encoder.encode(old), as: UTF8.self), String(decoding: try encoder.encode(new), as: UTF8.self))
                    print("parity settings \(root.lastPathComponent): \(a == b ? "same" : "different")")
                    if a != b {
                        let start = zip(a, b).prefix { $0 == $1 }.count
                        print("  old …\(a.dropFirst(max(0, start - 40)).prefix(200))\n  new …\(b.dropFirst(max(0, start - 40)).prefix(200))")
                    }
                    try Expect.equal(a, b, "parity.settings.\(root.lastPathComponent)")
                }
            }
            Step("the grammar reads every document like the old parser, dates as days") {
                var roots = [URL(fileURLWithPath: #filePath)
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent("Fixtures/accounting-example")]
                if let extra = ProcessInfo.processInfo.environment["EC_PARITY_PROJECT"], !extra.isEmpty {
                    roots.append(URL(fileURLWithPath: extra))
                }
                for root in roots {
                    let project = EntryCompilerProject(root: root)
                    let settings = try EntryCompilerSettingsLoader.load(from: project, trace: false)
                    let zone = settings.entry.defaultTimezone
                    let folder = project.url(ProjectLayout.documents)
                    let urls = project.contains(ProjectLayout.documents) ? try project.ecFileURLs(at: folder) : []
                    var differences = 0
                    var count = 0
                    // The old parser read a date as midnight UTC, the new one as midnight in the books' zone.
                    func described(_ documents: [ECDocument], zone: TimeZone) -> String {
                        documents.map { document in
                            "\(document.date.map { localDateString($0, timeZone: zone) } ?? "-") "
                                + String(describing: document).replacingOccurrences(
                                    of: #"date: Optional\([^)]*\)"#, with: "", options: .regularExpression
                                )
                        }.joined(separator: "\n")
                    }
                    for url in urls {
                        let source = try project.readECSource(at: url)
                        var lexer = EntryCompilerLexer(source: source, flavor: .documents)
                        let prepared = try lexer.prepareTokenStream(filePath: url.path)
                        let old = try ECDocumentFileParser(
                            core: .init(tokens: prepared.tokens, filePath: url.path, lineMap: prepared.lineMap, spanMap: prepared.spanMap),
                            defaultTimeZone: zone,
                            fileURL: url
                        ).parseDocumentsFile()
                        let new = try ECDocumentsReader(timeZone: zone).read(source, filePath: url.path)
                        count += old.count
                        let (a, b) = (described(old, zone: TimeZone(identifier: "UTC")!), described(new, zone: zone))
                        if a != b {
                            differences += 1
                            let start = zip(a, b).prefix { $0 == $1 }.count
                            print("  \(url.lastPathComponent)\n    old …\(a.dropFirst(max(0, start - 40)).prefix(200))\n    new …\(b.dropFirst(max(0, start - 40)).prefix(200))")
                        }
                    }
                    print("parity documents \(root.lastPathComponent): \(urls.count) files, \(count) documents, \(differences) differences")
                    try Expect.equal(differences, 0, "parity.documents.\(root.lastPathComponent)")
                }
            }
        }
    }
}
