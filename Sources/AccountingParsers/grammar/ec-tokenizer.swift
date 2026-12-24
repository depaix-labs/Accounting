import Accounting
import Foundation
import Lexing
import Position

/// The tokens an editor works with, from the grammar's lexer: keywords per kind of file, an entity
/// inside `for ( … )`, an account inside `in ( … )`, a free-text block as `keyword { text }`. It
/// never fails: what can't be read becomes a diagnostic.
public enum ECTokenizer {
    private static let lexers: [Bool: Result<GrammarLexer, any Error>] = [
        true: Result { try GrammarLexer(language: ECGrammar.lexical(freeText: true)) },
        false: Result { try GrammarLexer(language: ECGrammar.lexical(freeText: false)) },
    ]

    private static let moneyFields: Set<String> = [
        "debit", "credit", "dr", "cr", "gross", "net", "fee", "direct", "indirect",
        "amount", "residual_value", "residual", "salvage_value",
    ]

    public static func tokenize(
        _ source: String,
        flavor: EntryCompilerLexingFlavor
    ) -> EntryCompilerLexResult {
        let sets = EntryCompilerLexingSetsCache.pointer(for: flavor)
        let blockWords = flavor == .documents ? [] : EntryCompilerLexingSetsCache.string.keywords
        let places = Places(source)
        var tokens: [EntryCompilerToken] = []
        var spans: [PositionSpan] = []
        var ranges: [Range<Int>] = []
        var comments: [Range<Int>] = []
        var diagnostics: [EntryCompilerLexDiagnostic] = []

        func emit(_ token: EntryCompilerToken, _ scalars: Range<Int>) {
            tokens.append(token)
            spans.append(places.span(scalars))
            ranges.append(scalars)
        }
        func diagnose(_ kind: EntryCompilerLexDiagnosticKind, _ message: String, _ scalars: Range<Int>, _ lexeme: String? = nil) {
            diagnostics.append(.init(severity: .error, kind: kind, message: message, span: places.span(scalars), lexeme: lexeme))
        }
        func finish() -> EntryCompilerLexResult {
            emit(.eof, places.scalarCount..<places.scalarCount)
            return .init(tokens: tokens, spans: spans, diagnostics: diagnostics, scalarRanges: ranges, comments: comments)
        }

        guard let lexed = try? lexers[flavor != .documents]!.get().lex(source) else {
            return finish()
        }

        enum Reference { case none, awaitingEntity, awaitingAccount, entity, account }
        var reference = Reference.none
        let items = lexed.tokens
        var index = 0

        while index < items.count {
            let item = items[index]
            index += 1
            let scalars = places.scalars(item.range)

            switch item.token {
            case .eof:
                return finish()

            case .grammar_extra(let text):
                if text.hasPrefix("//") { comments.append(scalars) }

            case .error:
                let written = places.text(scalars)
                if written.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }) {
                    diagnose(.invalidNumberLiteral, "numeric literal contains non-ASCII digits: '\(written)'", scalars, written)
                } else {
                    diagnose(.invalidCharacter, "invalid character '\(written)'", scalars, written)
                }

            case .grammar_terminal(let name, let text):
                switch name {
                case "free_text":
                    let open = text.firstIndex(of: "{")!
                    let keyword = String(text[..<open]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let keywordEnd = scalars.lowerBound + keyword.unicodeScalars.count
                    let openAt = scalars.lowerBound + text[..<open].unicodeScalars.count
                    emit(.keyword(keyword), scalars.lowerBound..<keywordEnd)
                    emit(.lBrace, openAt..<openAt + 1)
                    let body = String(text[text.index(after: open)..<text.index(before: text.endIndex)])
                    emit(.string(body), openAt + 1..<scalars.upperBound - 1)
                    emit(.rBrace, scalars.upperBound - 1..<scalars.upperBound)

                case "date":
                    emit(.dateLiteral(text), scalars)

                case "quoted":
                    emit(.string(ECValues.unquoted(text)), scalars)

                case "number":
                    if reference == .account, text.allSatisfy(\.isNumber) {
                        emit(.account(text), scalars)
                        continue
                    }
                    let isMoney = tokens.count >= 2 && tokens[tokens.count - 1] == .equals && {
                        if case .keyword(let word) = tokens[tokens.count - 2] { return moneyFields.contains(word) }
                        if case .ident(let word) = tokens[tokens.count - 2] { return moneyFields.contains(word) }
                        return false
                    }()
                    guard isMoney ? ECValues.isMoney(text) : ECValues.isNumber(text),
                          let value = Decimal(string: text.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")) else {
                        diagnose(
                            .invalidNumberLiteral,
                            isMoney ? "'\(text)' isn't an amount; write 1200.00 or 1,200.00, with at most two decimals"
                                    : "invalid or unrepresentable numeric literal '\(text)'",
                            scalars, text
                        )
                        continue
                    }
                    emit(.number(value), scalars)

                case "identifier":
                    if blockWords.contains(text) {
                        emit(.keyword(text), scalars)
                        // `details` without a block: the old lexer stopped here, and so does this.
                        guard let next = items[index...].first(where: { !$0.token.isTrivia }) else { return finish() }
                        let nextScalars = places.scalars(next.range)
                        guard next.token.string() == "{" else {
                            diagnose(.missingBlockOpeningBrace, "expected '{' after free-text keyword", nextScalars.lowerBound..<nextScalars.lowerBound)
                            return finish()
                        }
                        emit(.lBrace, nextScalars)
                        let rest = nextScalars.upperBound..<places.scalarCount
                        diagnose(.unterminatedBlock, "unterminated free-text block", rest, places.text(rest))
                        emit(.string(places.text(rest)), rest)
                        return finish()
                    }
                    if sets.keywords.contains(text) {
                        if text == "for" { reference = .awaitingEntity }
                        if text == "in" { reference = .awaitingAccount }
                        emit(.keyword(text), scalars)
                        continue
                    }
                    switch reference {
                    case .entity: emit(.entity(text), scalars)
                    case .account: emit(.account(text), scalars)
                    default: emit(.ident(text), scalars)
                    }

                default:
                    switch text {
                    case "{": emit(.lBrace, scalars)
                    case "}": emit(.rBrace, scalars)
                    case "(":
                        if reference == .awaitingEntity { reference = .entity }
                        if reference == .awaitingAccount { reference = .account }
                        emit(.lPar, scalars)
                    case ")":
                        if reference == .entity || reference == .account { reference = .none }
                        emit(.rPar, scalars)
                    case "->": emit(.arrow, scalars)
                    case ".": emit(.dot, scalars)
                    case "=": emit(.equals, scalars)
                    case ",": emit(.comma, scalars)
                    case ";": emit(.semicolon, scalars)
                    case "#": emit(.hash, scalars)
                    default: diagnose(.invalidCharacter, "invalid character '\(text)'", scalars, text)
                    }
                }

            default:
                continue
            }
        }
        return finish()
    }

    /// Lines, columns and scalars of a source, by UTF-8 offset.
    private struct Places {
        let scalarsByByte: [Int]
        let lines: [Int]
        let columns: [Int]
        let source: [Unicode.Scalar]

        var scalarCount: Int { source.count }

        init(_ text: String) {
            source = Array(text.unicodeScalars)
            var byByte = [Int](repeating: 0, count: text.utf8.count + 1)
            var lines = [Int]()
            var columns = [Int]()
            var byte = 0
            var line = 1
            var column = 1
            for (index, scalar) in source.enumerated() {
                byByte[byte] = index
                lines.append(line)
                columns.append(column)
                byte += scalar.utf8.count
                if scalar == "\n" { line += 1; column = 1 } else { column += 1 }
            }
            byByte[byte] = source.count
            lines.append(line)
            columns.append(column)
            self.scalarsByByte = byByte
            self.lines = lines
            self.columns = columns
        }

        func scalars(_ range: Range<Position.Offset<Position.Unit.UTF8>>) -> Range<Int> {
            scalarsByByte[range.lowerBound.offset]..<scalarsByByte[range.upperBound.offset]
        }

        /// From the first scalar to the last one, both included; an empty range is a point.
        func span(_ range: Range<Int>) -> PositionSpan {
            let end = range.isEmpty ? range.lowerBound : range.upperBound - 1
            return PositionSpan(
                uncheckedStart: Position(uncheckedFile: nil, line: lines[range.lowerBound], column: columns[range.lowerBound]),
                uncheckedEnd: Position(uncheckedFile: nil, line: lines[end], column: columns[end])
            )
        }

        func text(_ range: Range<Int>) -> String {
            String(String.UnicodeScalarView(source[range]))
        }
    }
}

private extension Token {
    var isTrivia: Bool {
        switch self {
        case .grammar_extra, .whitespace, .newline, .comment_line, .comment_block: true
        default: false
        }
    }
}
