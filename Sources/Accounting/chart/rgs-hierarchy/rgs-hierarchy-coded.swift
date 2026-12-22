import Foundation

public enum RGSIdentifierHierarchy {
    public struct Problem: Sendable, Codable, CustomStringConvertible {
        public enum Kind: Sendable, Codable { case noParent(level: UInt8), multipleParents(level: UInt8, candidates: [String]) }
        public let childId: Int
        public let childCode: String
        public let childLevel: UInt8
        public let kind: Kind

        public var description: String {
            switch kind {
            case .noParent(let lvl):                 return "no parent at level \(lvl) for \(childCode)"
            case .multipleParents(let lvl, let cs):  return "multiple parents at level \(lvl) for \(childCode): \(cs.joined(separator: ","))"
            }
        }
    }

    public struct Result: Sendable {
        public let parentById: [Int:Int?]     // child → parent (nil for roots)
        public let problems: [Problem]
    }

    /// Build child→parent strictly from:
    ///   - code prefix: parent.code is a proper prefix of child.code
    ///   - level rule:  parent.level == child.level - 1
    ///
    /// Candidates are found by looking up each prefix of the child's code at the level above, not by
    /// scanning that level: linear in the number of nodes instead of quadratic.
    public static func build(from nodes: [RGSNode]) -> Result {
        struct Peer {
            let order: Int
            let id: Int
            let code: String
        }

        // Per level, per code: the nodes with that code, in input order.
        var byLevelCode: [UInt8: [Substring: [Peer]]] = [:]
        for (order, n) in nodes.enumerated() {
            let code = n.codes.code
            byLevelCode[n.level, default: [:]][code[...], default: []].append(Peer(order: order, id: n.id, code: code))
        }

        var parentById: [Int:Int?] = [:]
        var problems: [Problem] = []
        parentById.reserveCapacity(nodes.count)

        for index in nodes.indices {
            let level = nodes[index].level
            let id = nodes[index].id
            let code = nodes[index].codes.code
            if level <= 1 { parentById[id] = nil; continue }
            let wantLevel = level &- 1
            var cands: [Peer] = []
            if let peers = byLevelCode[wantLevel] {
                var end = code.startIndex
                while true {
                    // Every prefix, the empty one and the whole code included, as `hasPrefix` matches them.
                    if let found = peers[code[code.startIndex..<end]] {
                        cands.append(contentsOf: found.lazy.filter { $0.id != id })
                    }
                    guard end < code.endIndex else { break }
                    end = code.index(after: end)
                }
            }
            cands.sort { $0.order < $1.order }

            switch cands.count {
            case 0:
                problems.append(.init(childId: id, childCode: code, childLevel: level, kind: .noParent(level: wantLevel)))
                parentById[id] = nil
            case 1:
                parentById[id] = cands[0].id
            default:
                let best = cands.max(by: { $0.code.count < $1.code.count })!
                problems.append(.init(childId: id, childCode: code, childLevel: level,
                                      kind: .multipleParents(level: wantLevel, candidates: cands.map { $0.code }.sorted())))
                parentById[id] = best.id
            }
        }
        return .init(parentById: parentById, problems: problems)
    }
}
