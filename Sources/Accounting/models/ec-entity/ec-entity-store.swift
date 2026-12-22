import Foundation
import Position

public struct EntityStore: Sendable, Codable {
    public let byFull: [EntityKey: EntityDef]
    public let byAlias: [String: [EntityKey]]
    /// Every entity numbered from 1 in the order of its full identifier; reports key owners by it.
    /// Made once: it was sorted again on every lookup, once per entry line.
    public let idIndex: [EntityKey: Int]

    public init(_ map: [EntityKey: EntityDef]) {
        self.byFull = map
        var idx: [String:[EntityKey]] = [:]
        for k in map.keys { idx[k.alias.name, default: []].append(k) }
        self.byAlias = idx
        var ids: [EntityKey: Int] = [:]
        ids.reserveCapacity(map.count)
        for (offset, key) in map.keys
            .map({ ($0, $0.identifier(displaying: .fullchain)) })
            .sorted(by: { $0.1 < $1.1 })
            .enumerated()
        {
            ids[key.0] = offset + 1
        }
        self.idIndex = ids
    }

    private enum CodingKeys: String, CodingKey {
        case byFull
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try container.decode([EntityKey: EntityDef].self, forKey: .byFull))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(byFull, forKey: .byFull)
    }

    public func resolve(_ ref: EntityRef, at loc: Position?) throws -> EntityDef {
        // 1) Full key → direct lookup
        if let c = ref.`class`, let f = ref.family {
            let key = try EntityKey(class: c, family: f, alias: ref.alias)
            if let d = byFull[key] { return d }
            throw EntityStoreError.notFound(ref: ref.printable, at: loc)
        }

        // 2) Candidates by alias
        var all = byAlias[ref.alias.name] ?? []

        // 2b) NEW: ending-alias (suffix) fallback when alias bucket is empty.
        // e.g. ref.alias.name == "bulldog" should match "...#bulldog"
        if all.isEmpty {
            let needle = ref.alias.name.lowercased()
            var suffixMatches: [EntityKey] = []
            suffixMatches.reserveCapacity(16)

            // scan existing keys once
            var seen = Set<EntityKey>()
            for (key, _) in byFull where !seen.contains(key) {
                seen.insert(key)
                let parts = key.alias.string.lowercased().split(separator: "#")
                if let last = parts.last, last == needle {
                    suffixMatches.append(key)
                }
            }

            if !suffixMatches.isEmpty {
                all = suffixMatches
            }
        }

        guard !all.isEmpty else {
            throw EntityStoreError.notFound(ref: ref.printable, at: loc)
        }

        // Narrow by class/family (NO early ambiguous throws; we want root/#any prefs to apply)
        var base = all

        if let c = ref.`class` {
            let byClass = base.filter { $0.`class` == c }
            if byClass.count == 1 { return byFull[byClass[0]]! }
            if !byClass.isEmpty { base = byClass }
            else {
                // Treat provided class token as family if class had no hits
                let byFamily = base.filter { $0.family == c }
                if byFamily.count == 1 { return byFull[byFamily[0]]! }
                guard !byFamily.isEmpty else {
                    throw EntityStoreError.notFound(ref: ref.printable, at: loc)
                }
                base = byFamily
            }
        }

        if let f = ref.family {
            let byF = base.filter { $0.family == f }
            if byF.count == 1 { return byFull[byF[0]]! }
            guard !byF.isEmpty else {
                throw EntityStoreError.notFound(ref: ref.printable, at: loc)
            }
            base = byF
        }

        // Helpers
        func def(_ k: EntityKey) -> EntityDef { byFull[k]! }
        func fullID(_ k: EntityKey) -> String { k.identifier(displaying: .fullchain) }
        @inline(__always) func variants(of a: EntityAlias) -> [String] { a.variant ?? [] }
        @inline(__always) func lower(_ xs: [String]) -> [String] { xs.map { $0.lowercased() } }
        func ambiguous(_ cands: [EntityKey]) -> Error {
            EntityStoreError.ambiguousAlias(
                alias: ref.alias.string,
                candidates: cands.map(fullID),
                at: loc
            )
        }

        let refVars = lower(variants(of: ref.alias))
        let hasAny = refVars.contains("any")

        // 3) Explicit variants (not wildcard)
        if !refVars.isEmpty && !hasAny {
            let exact = base.filter { lower(variants(of: $0.alias)) == refVars }
            if exact.count == 1 { return def(exact[0]) }
            if exact.count > 1 { throw ambiguous(exact) }
            throw EntityStoreError.notFound(ref: ref.printable, at: loc)
        }

        // 4) '#any' wildcard semantics
        if hasAny {
            // 4a. Prefer explicit '#any' entity if present uniquely
            let exactAny = base.filter { lower(variants(of: $0.alias)) == refVars }
            if exactAny.count == 1 { return def(exactAny[0]) }

            // 4b. Prefer unique root (no variants)
            let roots = base.filter { variants(of: $0.alias).isEmpty }
            if roots.count == 1 { return def(roots[0]) }

            // 4c. Deterministic fallback: nearest to root (fewest variants), tie-break by full id
            if let chosen = base.min(by: { lhs, rhs in
                let lv = variants(of: lhs.alias).count
                let rv = variants(of: rhs.alias).count
                if lv != rv { return lv < rv }
                return fullID(lhs) < fullID(rhs)
            }) {
                return def(chosen)
            }
        }

        // 5) No variants supplied → prefer unique root if available
        if refVars.isEmpty {
            let roots = base.filter { variants(of: $0.alias).isEmpty }
            if roots.count == 1 { return def(roots[0]) }
        }

        // 6) If narrowing made it unique, return it
        if base.count == 1 { return def(base[0]) }

        // 7) Still ambiguous
        throw ambiguous(base)
    }

    var all: [EntityDef] { Array(byFull.values) }
    var count: Int { byFull.count }
}

public struct EntityStoreBuilder {
    public init() {}

    private var map: [EntityKey: EntityDef] = [:]

    public mutating func add(_ def: EntityDef) throws {
        if map[def.key] != nil { 
            throw EntityStoreError.duplicateKey(def.key) 
        }
        map[def.key] = def
    }

    public func freeze() -> EntityStore { EntityStore(map) }
}

public extension EntityStore {
    /// Every owner with a share on `date`. Together they have 100%; `validateOwnership` checks that.
    func ownershipSlices(asOf date: Date) -> [OwnershipSlice] {
        let idx = idIndex
        return byFull.values.compactMap { def in
            guard let share = def.ownership?.share(on: date),
                  share != .zero,
                  let id = idx[def.key]
            else { return nil }

            return OwnershipSlice(entityId: id, share: share)
        }
    }
}
