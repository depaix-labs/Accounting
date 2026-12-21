import Foundation
import Accounting

public extension EntryCompilerParsing {
    // Parse an account reference *flexibly* from entries:
    //   - numeric literals (with or without `account`) -> .code
    //   - single symbolic RGS names (with or without `account`) -> .identifier
    //   - dotted/arrow paths -> .path (legacy, not a local-account namespace)
    // Account definitions from config/accounts are not currently installed.
    @inlinable
    func parseAccountRefFlexible() throws -> AccountRef {
        // Single number
        if case let .number(n) = current {
            let code = String(try exactInteger(n))
            advance()
            return .code(code)
        }

        // Legacy "account" prefix
        switch current {
        case .ident("account"), .keyword("account"), .account("account"):
            advance()

            if current == .lPar {
                try expect(.lPar)

                switch current {
                case let .number(n):
                    let code = String(try exactInteger(n))
                    advance()
                    try expect(.rPar)
                    return .code(code)

                case let .account(raw):
                    advance()
                    try expect(.rPar)

                    if Int(raw) != nil {
                        return .code(raw)
                    }

                    return .identifier(raw)

                default:
                    let segs = readFlatSegments()
                    try expect(.rPar)

                    if let first = segs.first, Int(first) != nil {
                        return .code(first)
                    }
                    if segs.count == 1 {
                        return .identifier(segs[0])
                    }

                    return .path(segs)
                }
            }

            switch current {
            case let .number(n):
                let code = String(try exactInteger(n))
                advance()
                return .code(code)

            case let .account(raw):
                advance()

                if Int(raw) != nil {
                    return .code(raw)
                }

                return .identifier(raw)

            default:
                break
            }

        default:
            break
        }

        // Fallback: dotted/arrow segments, now widened to accept .account/.entity too
        let segs = readFlatSegments()

        if let first = segs.first, Int(first) != nil {
            return .code(first)
        }
        if segs.count == 1 {
            return .identifier(segs[0])
        }

        return .path(segs)
    }

    // Convenience: parse list of account refs inside "( ... )" with commas optional.
    @inlinable
    func parseAccountRefListInParens() throws -> [AccountRef] {
        try expect(.lPar)
        var out: [AccountRef] = []

        while current != .rPar && current != .eof {
            out.append(try parseAccountRefFlexible())

            if current == .comma {
                advance()
                continue
            }

            break
        }

        try expect(.rPar)
        return out
    }
}
