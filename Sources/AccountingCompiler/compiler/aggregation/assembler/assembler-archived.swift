import Accounting
import Foundation

// kept around for older debug method
extension RGSAssembler {
    /// Deterministic roll-up: climb SortingKey prefixes.
    /// Works even when parentId links are missing or partial.
    public static func rollupBySortingKey(
        _ seed: [Int: Decimal],
        idToKey: [Int: String],
        keyToId: [String: Int]
    ) -> [Int: Decimal] {
        var totals = seed
        for (leafId, amt) in seed where amt != 0 {
            guard let key = idToKey[leafId], !key.isEmpty else { continue }
            var curKey: String? = key
            while let k = curKey {
                // go to parent prefix
                guard let pk = RGSNodeSortingCode(key: k).parentKeyString, !pk.isEmpty else { break }
                if let pid = keyToId[pk] {
                    totals[pid, default: 0] += amt
                    curKey = pk
                } else {
                    // stop if parent prefix not mapped (should be rare)
                    break
                }
            }
        }
        return totals
    }
}

// replaced with newer version
// now we roll up by rgs code id
