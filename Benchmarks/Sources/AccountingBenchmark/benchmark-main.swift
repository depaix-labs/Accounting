import AccountingParsers
import Foundation
import GrammarParsing
import IO
import Lexing
import Readers

/// Lexes and parses every entry file of a project with the `.ec` grammar, several rounds, and
/// prints the fastest round of each and a fingerprint of the output, so a faster lexer or parser
/// can be shown to give the same tokens and trees.
///
///     b_accounting [project] [rounds]
///
/// The project defaults to `Tests/Fixtures/accounting-example`; give a copy of real books for
/// numbers that mean something.
@main
struct AccountingBenchmark {
    static func main() async throws {
        let arguments = CommandLine.arguments.dropFirst()
        let project = arguments.first.map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Tests/Fixtures/accounting-example")
        let rounds = arguments.dropFirst().first.flatMap(Int.init) ?? 5

        let entries = project.appendingPathComponent("entries")
        let files = try FileSystem.default.directory.entries(entries, recursive: true)
            .map(\.url)
            .filter { $0.pathExtension == "ec" }
            .sorted { $0.path < $1.path }
        let sources = try files.map { try TextFileReader($0).read(options: .init(decoding: .utf8, missingFilePolicy: .throwError, newlineNormalization: .preserve)).text }
        let bytes = sources.reduce(0) { $0 + $1.utf8.count }

        let language = try ECGrammar.entries()
        let lexer = try GrammarLexer(language: language)
        let parser = try GrammarParser(language: language)

        var lexing = Duration.seconds(1_000)
        var parsing = Duration.seconds(1_000)
        var tokens = Fingerprint()
        var trees = Fingerprint()
        let clock = ContinuousClock()
        for round in 0..<rounds {
            var lexed: [LexingResult] = []
            lexing = min(lexing, try clock.measure {
                lexed = try sources.map { try lexer.lex($0) }
            })
            var parsed: [GrammarParser.Node] = []
            parsing = min(parsing, try clock.measure {
                parsed = try zip(sources, files).map { try parser.parse($0, filePath: $1.path) }
            })
            if round == 0 {
                for result in lexed {
                    for token in result.tokens {
                        tokens.add("\(token.token)|\(token.range.lowerBound.offset)|\(token.range.upperBound.offset)")
                    }
                }
                for tree in parsed {
                    trees.add(tree)
                }
            }
        }

        print("files \(files.count), \(bytes / 1024) KiB, \(tokens.count) tokens, \(trees.count) nodes")
        print("lex    \(lexing.milliseconds) ms (fastest of \(rounds))")
        print("parse  \(parsing.milliseconds) ms, lexing included")
        print("tokens \(tokens.hex)")
        print("trees  \(trees.hex)")
    }
}

/// FNV-1a over everything added, in order.
struct Fingerprint {
    private(set) var value: UInt64 = 0xcbf2_9ce4_8422_2325
    private(set) var count = 0

    mutating func add(_ text: String) {
        count += 1
        for byte in text.utf8 {
            value = (value ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        value = (value ^ 0xff) &* 0x0000_0100_0000_01b3
    }

    mutating func add(_ node: GrammarParser.Node) {
        add("\(node.name)|\(node.field ?? "")|\(node.text ?? "")|\(node.range.lowerBound.offset)|\(node.range.upperBound.offset)|\(node.children.count)")
        for child in node.children {
            add(child)
        }
    }

    var hex: String {
        String(value, radix: 16)
    }
}

extension Duration {
    var milliseconds: String {
        String(format: "%.1f", Double(components.seconds) * 1_000 + Double(components.attoseconds) / 1e15)
    }
}
