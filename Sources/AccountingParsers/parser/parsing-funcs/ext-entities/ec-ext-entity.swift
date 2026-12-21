import Foundation
import Accounting

// Parsing helpers (segments already normalized: unit(x) → "#x")
public extension EntryCompilerParsing {
    /// Build an EntityRef from 1..3 flat segments (entries; alias-only allowed)
    @inline(__always)
    func makeEntityRef(from segs: [String]) throws -> EntityRef {
        switch segs.count {
        case 1:
            return .init(class: nil, family: nil, alias: try EntityAlias.parse(segs[0]))

        case 2:
            return .init(class: segs[0], family: nil, alias: try EntityAlias.parse(segs[1]))

        case 3:
            return .init(class: segs[0], family: segs[1], alias: try EntityAlias.parse(segs[2]))

        default:
            throw ParserError.unexpectedToken(
                current,
                expected: "1..3 segments for entity path",
                at: loc()
            )
        }
    }

    @inline(__always)
    func parseEntityRefFlexible() throws -> EntityRef {
        if current == .lPar {
            return try parseEntityRefInParens()
        }

        switch current {
        case .keyword("placeholder"), .ident("placeholder"):
            return try parsePlaceholderEntityRef()

        default:
            break
        }

        return try makeEntityRef(from: readFlatSegments())
    }

    @inline(__always)
    func parseEntityRefInParens() throws -> EntityRef {
        let (_, segs) = try readSegmentsUntilRPar(allowAllAsAlias: true)
        return try makeEntityRef(from: segs)
    }
}

// entry: resolving refs against the built store

public extension EntryCompilerParsing {
    @inline(__always)
    func parsePlaceholderEntityRef() throws -> EntityRef {
        switch current {
        case .keyword("placeholder"), .ident("placeholder"):
            advance()

        default:
            throw ParserError.unexpectedToken(
                current,
                expected: "placeholder",
                at: loc()
            )
        }

        try expect(.lPar)

        let rawKind: String
        switch current {
        case let .ident(s), let .keyword(s), let .entity(s):
            rawKind = s
            advance()

        default:
            throw ParserError.unexpectedToken(
                current,
                expected: "placeholder kind",
                at: loc()
            )
        }

        guard let kind = EntityPlaceholderKind(rawValue: rawKind) else {
            throw ParserError.unexpectedToken(
                current,
                expected: EntityPlaceholderKind.allCases.map(\.rawValue).joined(separator: "|"),
                at: loc()
            )
        }

        try expect(.rPar)
        return try EntityRef(placeholder: EntityPlaceholder(kind))
    }
}
