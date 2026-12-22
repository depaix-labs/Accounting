import Accounting
import Foundation
import TestFlows

extension AccountingTestFlowsSuite {
    /// The parent of every RGS node, found by code prefix one level up: same parents and problems as
    /// the original scan over the whole level, which made every command slow.
    static var accountingRGSHierarchyFlow: TestFlow {
        TestFlow("accounting-rgs-hierarchy", tags: ["accounting", "chart"]) {
            Step("parents and problems equal the full scan, ties and gaps included") {
                let shape: [(Int, String, UInt8)] = [
                    (1, "B", 1), (2, "W", 1),
                    (3, "BLim", 2), (4, "BEiv", 2), (5, "WOmz", 2),
                    (6, "BLimBan", 3), (7, "BLimKas", 3), (8, "BEivKap", 3),
                    (9, "BLimBanRba", 4), (10, "BLimBanRba", 4),
                    (11, "BLi", 3),
                    (12, "BLimBanRbaX", 5),  // two parents with the same code: the first wins
                    (13, "WOrphan", 3),      // no parent at level 2
                    (14, "BEivKapPrs", 4), (15, "B", 2), (16, "BEivKapPrsA", 5),
                    (17, "BLimBanRba", 5),   // its own code one level up counts as a prefix
                ]
                let nodes = try shape.map { id, code, level in
                    try RGSNode(
                        id: id,
                        codes: .init(code: code),
                        labels: .init(short: code, long: code),
                        direction: .debit,
                        level: level,
                        temporality: code.hasPrefix("W") ? .duration : .instant,
                        side: code.hasPrefix("W") ? .profitLoss : .balance,
                        omslagId: nil,
                        directionSign: nil,
                        xlsx: nil,
                        xbrl: nil
                    )
                }
                let fast = RGSIdentifierHierarchy.build(from: nodes)
                let slow = scan(nodes)
                try Expect.equal(fast.parentById.count, slow.parents.count, "every node")
                for (child, parent) in slow.parents {
                    try Expect.equal(fast.parentById[child] ?? nil, parent, "parent of \(child)")
                }
                try Expect.equal(fast.problems.map(\.description), slow.problems, "problems")
                try Expect.equal(fast.parentById[12] ?? nil, 9, "first of equal codes")
                try Expect.equal(fast.parentById[17] ?? nil, 9, "equal code one level up")
                try Expect.equal(fast.parentById[13] ?? nil, nil, "orphan")
            }
        }
    }

    /// The original algorithm, kept here as the reference.
    private static func scan(_ nodes: [RGSNode]) -> (parents: [Int: Int?], problems: [String]) {
        let byLevel = Dictionary(grouping: nodes, by: { $0.level })
        var parents: [Int: Int?] = [:]
        var problems: [String] = []
        for n in nodes {
            if n.level <= 1 { parents[n.id] = nil; continue }
            let want = n.level &- 1
            let cands = (byLevel[want] ?? []).filter { n.codes.code.hasPrefix($0.codes.code) && $0.id != n.id }
            switch cands.count {
            case 0:
                problems.append("no parent at level \(want) for \(n.codes.code)")
                parents[n.id] = nil
            case 1:
                parents[n.id] = cands[0].id
            default:
                problems.append("multiple parents at level \(want) for \(n.codes.code): \(cands.map(\.codes.code).sorted().joined(separator: ","))")
                parents[n.id] = cands.max(by: { $0.codes.code.count < $1.codes.code.count })!.id
            }
        }
        return (parents, problems)
    }
}
