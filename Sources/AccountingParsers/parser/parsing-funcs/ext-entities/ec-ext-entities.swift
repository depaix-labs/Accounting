import Foundation
import Accounting
import plate
import Position

public extension EntryCompilerParsing {
    @inlinable
    func parseEntityBlock(
        fileURL: URL?,
        defaultTZ: TimeZone
    ) throws -> [EntityDef] {   // RETURN ARRAY
        let (ic, ifa) = fileURL.map(inferClassFamily) ?? (nil, nil)
        return try parseEntityBlock(inferredClass: ic, inferredFamily: ifa, defaultTZ: defaultTZ)
    }

    @inlinable
    func parseEntityBlock(
        inferredClass: String?,
        inferredFamily: String?,
        defaultTZ: TimeZone
    ) throws -> [EntityDef] { // RETURN ARRAY
        try expect(.keyword("entity"))
        try expect(.lBrace)

        var key: EntityKey?
        var displayName: String?
        var details: String?
        var metadata: [String:String] = [:]
        var dep: DepreciationConfigDraft?
        var extraDefs: [EntityDef] = []              // collect unit/variant outputs
        var ownershipStart: OwnershipState?
        var ownershipChanges: [OwnershipChange]?
        var ownershipPlace: Position?
        var collapses = false

        let hint = _entityPathHint(fileURL: nil, inferredClass: inferredClass, inferredFamily: inferredFamily)

        while current != .rBrace && current != .eof {
            if parseTypeDirective(into: &metadata) { 
                core.trace("  type → \(metadata["type"] ?? "")")
                continue 
            }

            if parseDomainDirective(into: &metadata) {
                core.trace("  domain.* set")
                continue 
            }

            if parseContentBlock(into: &metadata) {
                core.trace("  content.* set")
                continue 
            }

            switch current {
            case .keyword("use"):
                advance()
                try expect(.keyword("alias"))

                let segs: [String]
                if current == .lPar {
                    let (_, s) = try readSegmentsUntilRPar(allowAllAsAlias: true)
                    segs = s
                } else {
                    segs = readFlatSegments()
                    guard !segs.isEmpty else {
                        throw ParserError.unexpectedToken(current, expected: "(<path>) or <alias>", at: loc())
                    }
                }

                let ref = try makeEntityRef(from: segs)
                let c = ref.`class` ?? inferredClass
                let f = ref.family ?? inferredFamily

                if c == nil {
                    throw InferenceError.missingEntityClass(
                        alias: ref.alias.string,
                        filePathHint: hint.replacingOccurrences(of: "<family>", with: f ?? "<family>"),
                        location: loc()
                    )
                }
                if f == nil {
                    throw InferenceError.missingEntityFamily(
                        alias: ref.alias.string,
                        filePathHint: hint.replacingOccurrences(of: "<class>", with: c ?? "<class>"),
                        location: loc()
                    )
                }
                key = try EntityKey(class: c!, family: f!, alias: ref.alias)
                core.trace("  use alias \(ref.alias.string) → \(key!.identifier(displaying: .fullchain))")

            case .ident("ownership"), .keyword("ownership"):
                guard ownershipStart == nil else {
                    throw ParserError.unexpectedToken(current, expected: "one ownership block", at: loc())
                }
                ownershipPlace = loc()
                ownershipStart = try parseOwnershipStart(tz: defaultTZ)
                core.trace("  ownership { … }")

            case .ident("rollforward"), .keyword("rollforward"):
                guard ownershipChanges == nil else {
                    throw ParserError.unexpectedToken(current, expected: "one rollforward block", at: loc())
                }
                ownershipPlace = loc()
                ownershipChanges = try parseOwnershipChanges(tz: defaultTZ)
                core.trace("  rollforward { … }")

            case .ident("collapses"), .keyword("collapses"):
                ownershipPlace = ownershipPlace ?? loc()
                collapses = true
                advance()
                core.trace("  collapses")

            case .ident("display"), .keyword("display"):
                let txt = try parseFreeTextBlock(named: "display")
                displayName = txt
                core.trace("  display { … }")

            case .ident("details"), .keyword("details"):
                let txt = try parseFreeTextBlock(named: "details")
                details = txt
                metadata["details"] = txt
                core.trace("  details { … }")

            case .ident("metadata"), .keyword("metadata"):
                metadata.merge(try parseStringMapBlock(named: "metadata")) { $1 }
                core.trace("  metadata { ... } (\(metadata.count) keys)")

            case .ident("depreciation"), .keyword("depreciation"):
                dep = try parseDepreciationBlock(meta: &metadata, tz: defaultTZ)   // ← pass tz
                core.trace("  depreciation { … }")

            // Nested blocks that produce additional concrete aliases
            case .keyword("variant"), .ident("variant"):
                guard let k = key else {
                    throw ParserError.unexpectedToken(current, expected: "use alias before variant", at: loc())
                }
                let defs = try parseVariantBlocks(baseKey: k)
                core.trace("  variant → +\(defs.count) def(s)")
                extraDefs.append(contentsOf: defs)

            case .keyword("unit"), .ident("unit"):
                guard let k = key else {
                    throw ParserError.unexpectedToken(current, expected: "use alias before unit", at: loc())
                }
                let defs = try parseUnitBlocks(baseKey: k, defaultTZ: defaultTZ)
                core.trace("  unit → +\(defs.count) def(s)")
                extraDefs.append(contentsOf: defs)

            default:
                throw ParserError.unexpectedToken(
                    current,
                    expected: "use alias / display / details / metadata / depreciation / type / domain / content / ownership / rollforward / variant / unit",
                    at: loc()
                )
            }
        }

        try expect(.rBrace)
        guard let k = key else {
            throw ParserError.unexpectedToken(current, expected: "use alias (<class[.family].alias>)", at: loc())
        }

        var defs: [EntityDef] = []

        let ownership = try ownershipPlace.flatMap { place in
            try makeOwnershipTimeline(
                start: ownershipStart,
                changes: ownershipChanges ?? [],
                collapses: collapses,
                tz: defaultTZ,
                at: place
            )
        }

        let base = EntityDef(
            key: k,
            displayName: displayName,
            details: details,
            metadata: metadata,
            depreciation: nil,
            depreciationDraft: dep,
            ownership: ownership
        )
        defs.append(base)
        defs.append(contentsOf: extraDefs)
        core.trace("  end entity → total \(defs.count) def(s)")
        return defs
    }

    @inlinable
    func makeOwnershipTimeline(
        start: OwnershipState?,
        changes: [OwnershipChange],
        collapses: Bool,
        tz: TimeZone,
        at place: Position
    ) throws -> OwnershipTimeline {
        guard let start else {
            throw ParserError.invalid("There is no ownership block to start from.", at: place)
        }

        do throws(OwnershipTimeline.Error) {
            return try OwnershipTimeline(start: start, changes: changes, collapses: collapses)
        } catch {
            throw ParserError.invalid(error.message(timeZone: tz), at: place)
        }
    }
}
