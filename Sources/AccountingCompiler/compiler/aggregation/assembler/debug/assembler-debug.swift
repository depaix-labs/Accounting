import Accounting
// ---------- DEBUG helpers (drop-in) ----------

import Foundation

extension RGSAssembler {
    // debug variant of makeMaps — more robust key normalization and logging
    public static func makeMapsDebug(from chart: CompiledChart, verbose: Bool = true) throws -> RGSAssemblerResult {
        let ch = try chart.ensuringIndex(enrichNodes: true, strict: false)
        guard let idx = ch.index else { fatalError("index missing") }

        var kindById: [Int: StatementKind] = [:]
        var sortKeyById: [Int: String] = [:]
        var directionById: [Int: Direction] = [:]
        var parentById: [Int: Int] = [:]
        var keyToId: [String: Int] = [:]
        var nameById: [Int: String] = [:]

        // normalize the index's keyToId into trimmed canonical keys
        for (k, id) in idx.bySortKey {
            let nk = k.trimmingCharacters(in: .whitespacesAndNewlines)
            if keyToId[nk] != nil {
                // duplicate detected; log if verbose
                if verbose {
                    let msg = "RGSIndex: duplicate sort-key (index) '\(nk)' -> ignoring duplicate for id \(id)\n"
                    FileHandle.standardError.write(Data(msg.utf8))
                }
                // keep first inserted
            } else {
                keyToId[nk] = id
            }
        }

        // build maps; ensure sort keys used here are normalized like index keys
        var missingParentLookups: [(id: Int, key: String, parentKey: String)] = []
        for n in ch.nodes {
            if let x = n.xlsx {
                let rawKey = x.cachedSortingKey
                let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
                sortKeyById[n.id] = key
                if let pid = x.links.parentId {
                    parentById[n.id] = pid
                } else {
                    // try parent prefix lookup using normalized key
                    if let pkey = RGSNodeSortingCode(key: key).parentKeyString {
                        let pk = pkey.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let pid = keyToId[pk] {
                            parentById[n.id] = pid
                        } else {
                            missingParentLookups.append((n.id, key, pk))
                        }
                    }
                }
                directionById[n.id] = n.direction
                nameById[n.id] = n.labels.short
                if n.codes.code.hasPrefix("B") { kindById[n.id] = .balance }
                else if n.codes.code.hasPrefix("W") { kindById[n.id] = .income }
            } else {
                directionById[n.id] = n.direction
                nameById[n.id] = n.labels.short
            }
        }

        if verbose {
            let totalNodes = ch.nodes.count
            let mappedParents = parentById.count
            let msgs = """
            RGS makeMapsDebug: nodes=\(totalNodes), parentLinksResolved=\(mappedParents)
            Missing parent lookups: \(missingParentLookups.count)
            """
            FileHandle.standardError.write(Data((msgs + "\n").utf8))
            // print some sample missing parent key lookups
            for m in missingParentLookups.prefix(20) {
                let s = "  missing: id=\(m.id) key='\(m.key)' parentKeyCandidate='\(m.parentKey)'\n"
                FileHandle.standardError.write(Data(s.utf8))
            }
            if !missingParentLookups.isEmpty {
                FileHandle.standardError.write(Data("Tip: run RGSIndex.build(..., strict:true) to detect duplicate/missing keys early.\n".utf8))
            }
        }

        return .init(
            totalsById: [:],
            kindById: kindById,
            sortKeyById: sortKeyById,
            directionById: directionById,
            parentById: parentById,
            keyToId: keyToId,
            nameById: nameById
        )
    }

    // Debug: dump each node's keys + candidate parents
    public static func dumpParentCandidates(_ ch: CompiledChart) {
        guard let idx = ch.index else {
            fputs("dumpParentCandidates: no index\n", stderr)
            return
        }
        for n in ch.nodes {
            let id = n.id
            let code = n.codes.code
            let name = n.labels.short
            let key = n.xlsx?.cachedSortingKey ?? "<no-key>"
            let xParent = n.xlsx?.links.parentId.map { String($0) } ?? "<nil>"
            let pkey = (key.isEmpty ? nil : RGSNodeSortingCode(key: key).parentKeyString) ?? "<no-parentKey>"
            let resolvedByKey = pkey != "<no-parentKey>" ? (idx.bySortKey[pkey]?.description ?? "<missing>") : "<na>"
            let line = "NODE id=\(id) code=\(code) key='\(key)' name='\(name)' x.parent=\(xParent) parentKey='\(pkey)' indexLookup=\(resolvedByKey)\n"
            FileHandle.standardError.write(Data(line.utf8))
        }
    }

    public func debugChain(forIdentifier idOrCode: String, ch: CompiledChart, maps: RGSAssemblerResult, index: RGSIndex) {
        // try code → id first
        var id: Int? = nil
        if let i = index.byIdentifier[idOrCode] { id = i }
        else if let i = Int(idOrCode) { id = i } // allow id input
        guard let start = id else {
            FileHandle.standardError.write(Data(("debugChain: no id for '\(idOrCode)'\n").utf8))
            return
        }
        var cur = start
        var out: [String] = []
        while true {
            let key = maps.sortKeyById[cur] ?? "<no-key>"
            let name = maps.nameById[cur] ?? "<no-name>"
            out.append("\(cur) [\(key)] \(name)")
            if let p = maps.parentById[cur] {
                cur = p
                continue
            }
            // fallback by key
            if let k = maps.sortKeyById[cur],
               let pk = RGSNodeSortingCode(key: k).parentKeyString,
               let pid = maps.keyToId[pk] {
                cur = pid
                continue
            }
            break
        }
        FileHandle.standardError.write(Data(("CHAIN for \(idOrCode):\n" + out.joined(separator: "  ->  ") + "\n").utf8))
    }
}
