import Foundation
import Accounting
import Position

public struct EntryCompilerLexer: EntryCompilerLexing, Sendable {
    public let scalars: [UnicodeScalar]
    public var index: Int = 0

    public var detailsState: EntryCompilerDetailsState = .none
    public var referenceState: EntryCompilerReferenceState = .none

    public var line: Int = 1
    public var column: Int = 1

    public var lastConsumedLine: Int = 1
    public var lastConsumedColumn: Int = 0

    public var diagnostics: [EntryCompilerLexDiagnostic] = []
    private var previousTokens: (EntryCompilerToken?, EntryCompilerToken?) = (nil, nil)
    public var lastTokenSpan: PositionSpan?
    public private(set) var lastTokenScalarRange: Range<Int>?

    private var currentTokenStartIndex: Int = 0

    public let lexingSets: EntryCompilerLexingSets

    private let stringKeywordSet: Set<String>

    public init(
        source: String,
        flavor: EntryCompilerLexingFlavor
    ) {
        self.scalars = Array(source.unicodeScalars)
        self.lexingSets = EntryCompilerLexingSetsCache.pointer(for: flavor)

        switch flavor {
        case .entries, .transactions:
            self.stringKeywordSet = EntryCompilerLexingSetsCache.string.keywords

        case .settings, .accounts, .entities, .string, .fallback:
            self.stringKeywordSet = EntryCompilerLexingSetsCache.string.keywords

        case .documents:
            self.stringKeywordSet = []
        }
    }

    private mutating func span(
        startLine: Int,
        startColumn: Int,
        endLine: Int,
        endColumn: Int
    ) -> PositionSpan {
        PositionSpan(
            uncheckedStart: Position(
                uncheckedFile: nil,
                line: startLine,
                column: startColumn
            ),
            uncheckedEnd: Position(
                uncheckedFile: nil,
                line: endLine,
                column: endColumn
            )
        )
    }

    private mutating func emitToken(
        _ token: EntryCompilerToken,
        startLine: Int,
        startColumn: Int
    ) -> EntryCompilerToken {
        let consumedAfterStart =
            (lastConsumedLine > startLine)
            || (lastConsumedLine == startLine && lastConsumedColumn >= startColumn)

        let endLine = consumedAfterStart ? lastConsumedLine : startLine
        let endColumn = consumedAfterStart ? lastConsumedColumn : startColumn

        lastTokenSpan = span(
            startLine: startLine,
            startColumn: startColumn,
            endLine: endLine,
            endColumn: endColumn
        )
        lastTokenScalarRange = currentTokenStartIndex..<index
        previousTokens = (previousTokens.1, token)

        return token
    }

    /// Whether the next number is an amount of money: `debit = `, `direct = ` and so on.
    private var followsMoneyField: Bool {
        guard previousTokens.1 == .equals else {
            return false
        }

        switch previousTokens.0 {
        case .keyword(let name), .ident(let name):
            return ["debit", "credit", "dr", "cr", "gross", "net", "fee", "direct", "indirect", "amount", "residual_value", "residual", "salvage_value"].contains(name)
        default:
            return false
        }
    }

    private mutating func emitEOF() -> EntryCompilerToken {
        lastTokenScalarRange = index..<index
        lastTokenSpan = span(
            startLine: line,
            startColumn: column,
            endLine: line,
            endColumn: column
        )

        return .eof
    }

    private mutating func appendDiagnostic(
        severity: EntryCompilerLexDiagnosticSeverity = .error,
        kind: EntryCompilerLexDiagnosticKind,
        message: String,
        startLine: Int,
        startColumn: Int,
        endLine: Int? = nil,
        endColumn: Int? = nil,
        lexeme: String? = nil
    ) {
        let span = PositionSpan(
            uncheckedStart: Position(
                uncheckedFile: nil,
                line: startLine,
                column: startColumn
            ),
            uncheckedEnd: Position(
                uncheckedFile: nil,
                line: endLine ?? startLine,
                column: endColumn ?? startColumn
            )
        )

        diagnostics.append(
            EntryCompilerLexDiagnostic(
                severity: severity,
                kind: kind,
                message: message,
                span: span,
                lexeme: lexeme
            )
        )
    }

    public mutating func nextToken() -> EntryCompilerToken {
        lastTokenSpan = nil
        lastTokenScalarRange = nil

        while true {
            if detailsState == .awaitingContent {
                currentTokenStartIndex = index
                let startLine = line
                let startColumn = column

                let result = readUntilClosingBraceVerbatimResult()

                if result.terminated {
                    detailsState = .awaitingClose
                } else {
                    detailsState = .none
                    appendDiagnostic(
                        kind: .unterminatedBlock,
                        message: "unterminated free-text block",
                        startLine: startLine,
                        startColumn: startColumn,
                        endLine: lastConsumedLine,
                        endColumn: max(lastConsumedColumn, startColumn),
                        lexeme: result.text
                    )
                }

                return emitToken(
                    .string(result.text),
                    startLine: startLine,
                    startColumn: startColumn
                )
            }

            skipWhitespaceAndComments()
            currentTokenStartIndex = index

            let startLine = line
            let startColumn = column

            switch detailsState {
            case .awaitingOpen:
                guard peek() == "{" else {
                    detailsState = .none
                    appendDiagnostic(
                        kind: .missingBlockOpeningBrace,
                        message: "expected '{' after free-text keyword",
                        startLine: startLine,
                        startColumn: startColumn
                    )
                    return emitEOF()
                }

                advance()
                detailsState = .awaitingContent
                return emitToken(
                    .lBrace,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case .awaitingClose:
                guard peek() == "}" else {
                    detailsState = .none
                    appendDiagnostic(
                        kind: .missingBlockClosingBrace,
                        message: "expected '}' to close free-text block",
                        startLine: startLine,
                        startColumn: startColumn
                    )
                    return emitEOF()
                }

                advance()
                detailsState = .none
                return emitToken(
                    .rBrace,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case .awaitingContent:
                break

            case .none:
                break
            }

            if let lit = scanDateLiteral() {
                return emitToken(
                    .dateLiteral(lit),
                    startLine: startLine,
                    startColumn: startColumn
                )
            }

            guard let c = peek() else {
                return emitEOF()
            }

            if c == "\"" {
                advance()

                let result = readQuotedLiteralResult()

                if !result.terminated {
                    appendDiagnostic(
                        kind: .unterminatedQuotedString,
                        message: "unterminated quoted string",
                        startLine: startLine,
                        startColumn: startColumn,
                        endLine: lastConsumedLine,
                        endColumn: max(lastConsumedColumn, startColumn),
                        lexeme: result.text
                    )
                }

                return emitToken(
                    .string(result.text),
                    startLine: startLine,
                    startColumn: startColumn
                )
            }

            switch c {
            case "{":
                advance()
                return emitToken(
                    .lBrace,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case "}":
                advance()
                return emitToken(
                    .rBrace,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case "(":
                advance()

                switch referenceState {
                case .awaitingEntityOpen:
                    referenceState = .entity

                case .awaitingAccountOpen:
                    referenceState = .account

                case .none, .entity, .account:
                    break
                }

                return emitToken(
                    .lPar,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case ")":
                advance()

                switch referenceState {
                case .entity, .account:
                    referenceState = .none

                case .none, .awaitingEntityOpen, .awaitingAccountOpen:
                    break
                }

                return emitToken(
                    .rPar,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case "-":
                if peek(aheadBy: 1) == ">" {
                    advance()
                    advance()

                    return emitToken(
                        .arrow,
                        startLine: startLine,
                        startColumn: startColumn
                    )
                }

            case ".":
                advance()
                return emitToken(
                    .dot,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case "=":
                advance()
                return emitToken(
                    .equals,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case ",":
                advance()
                return emitToken(
                    .comma,
                    startLine: startLine,
                    startColumn: startColumn
                )

            case "#":
                advance()
                return emitToken(
                    .hash,
                    startLine: startLine,
                    startColumn: startColumn
                )

            default:
                break
            }

            if CharacterSet.decimalDigits.contains(c) {
                switch referenceState {
                case .account:
                    let raw = readDigitsRaw()
                    return emitToken(
                        .account(raw),
                        startLine: startLine,
                        startColumn: startColumn
                    )

                case .none, .awaitingEntityOpen, .awaitingAccountOpen, .entity:
                    // Unicode decimal digits cannot be consumed by the ASCII number scanner.
                    // Reject them explicitly and advance; otherwise lexing can loop forever.
                    guard c.value >= 48 && c.value <= 57 else {
                        let raw = readDigitsRaw()
                        appendDiagnostic(
                            kind: .invalidNumberLiteral,
                            message: "numeric literal contains non-ASCII digits: '\(raw)'",
                            startLine: startLine,
                            startColumn: startColumn,
                            endLine: lastConsumedLine,
                            endColumn: lastConsumedColumn,
                            lexeme: raw
                        )
                        continue
                    }
                    if followsMoneyField {
                        let amount = readMoneyResult()
                        guard let value = amount.value else {
                            appendDiagnostic(
                                kind: .invalidNumberLiteral,
                                message: "'\(amount.raw)' isn't an amount; write 1200.00 or 1,200.00, with at most two decimals",
                                startLine: startLine,
                                startColumn: startColumn,
                                endLine: lastConsumedLine,
                                endColumn: lastConsumedColumn,
                                lexeme: amount.raw
                            )
                            continue
                        }
                        return emitToken(
                            .number(value),
                            startLine: startLine,
                            startColumn: startColumn
                        )
                    }
                    let number = readNumberResult()
                    guard let value = number.value else {
                        appendDiagnostic(
                            kind: .invalidNumberLiteral,
                            message: "invalid or unrepresentable numeric literal '\(number.raw)'",
                            startLine: startLine,
                            startColumn: startColumn,
                            endLine: lastConsumedLine,
                            endColumn: lastConsumedColumn,
                            lexeme: number.raw
                        )
                        continue
                    }
                    return emitToken(
                        .number(value),
                        startLine: startLine,
                        startColumn: startColumn
                    )
                }
            }

            if CharacterSet.letters.union(CharacterSet(charactersIn: "_")).contains(c) {
                let ident = readIdent()

                if stringKeywordSet.contains(ident) {
                    detailsState = .awaitingOpen
                    return emitToken(
                        .keyword(ident),
                        startLine: startLine,
                        startColumn: startColumn
                    )
                } else if lexingSets.keywords.contains(ident) {
                    if ident == "for" {
                        referenceState = .awaitingEntityOpen
                    } else if ident == "in" {
                        referenceState = .awaitingAccountOpen
                    }

                    return emitToken(
                        .keyword(ident),
                        startLine: startLine,
                        startColumn: startColumn
                    )
                } else {
                    switch referenceState {
                    case .entity:
                        return emitToken(
                            .entity(ident),
                            startLine: startLine,
                            startColumn: startColumn
                        )

                    case .account:
                        return emitToken(
                            .account(ident),
                            startLine: startLine,
                            startColumn: startColumn
                        )

                    case .none, .awaitingEntityOpen, .awaitingAccountOpen:
                        return emitToken(
                            .ident(ident),
                            startLine: startLine,
                            startColumn: startColumn
                        )
                    }
                }
            }

            appendDiagnostic(
                kind: .invalidCharacter,
                message: "invalid character '\(Character(c))'",
                startLine: startLine,
                startColumn: startColumn,
                lexeme: String(Character(c))
            )

            advance()
        }
    }
}
