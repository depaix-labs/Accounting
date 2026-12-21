import Foundation
import Accounting

public extension EntryCompilerParsing {
    func parseAccountPath() throws -> AccountPath {
        switch current {
        case .ident("account"), .keyword("account"):
            break

        default:
            throw ParserError.unexpectedToken(
                current,
                expected: "account",
                at: loc()
            )
        }

        advance()
        try expect(.lPar)
        let (_, segs) = try readSegmentsUntilRPar(allowAllAsAlias: true)
        return try AccountPath(segments: segs)
    }

    func parseAccountGroup(flexible: Bool) throws -> AccountPath {
        if flexible {
            switch current {
            case .ident("account"), .keyword("account"):
                return try parseAccountPath()

            case .ident, .account:
                let segs = readFlatSegments()
                guard !segs.isEmpty else {
                    throw ParserError.unexpectedToken(
                        current,
                        expected: "account path",
                        at: loc()
                    )
                }
                return try AccountPath(segments: segs)

            default:
                break
            }
        }

        switch current {
        case let .number(n):
            advance()
            return try AccountPath(segments: ["\(n)"])

        case let .account(raw):
            advance()
            return try AccountPath(segments: [raw])

        case .lPar:
            try expect(.lPar)
            let (_, segs) = try readSegmentsUntilRPar(allowAllAsAlias: true)
            return try AccountPath(segments: segs)

        default:
            throw ParserError.unexpectedToken(
                current,
                expected: "number, dotted path, or (…)",
                at: loc()
            )
        }
    }
}
