import Accounting
import Foundation

public enum RGSAssembleSection: Sendable {
    public enum Balance: String, Sendable, Codable, CaseIterable {
        case assets, equity, liabilities
    }
    public enum Income: String, Sendable, Codable, CaseIterable {
        case profitLoss // placeholder; extend later
    }
    public enum Cash: String, Sendable, Codable, CaseIterable {
        case operating, investing, financing // placeholder; extend later
    }
}

public extension RGSAssembler {

    // (Optional) resolve section roots if you still want to read the rolled totals at A/J/K directly
    static func resolveSectionRoot(_ letter: String, maps: RGSAssemblerResult) throws -> (key: String, id: Int) {
        let candidates = ["B.\(letter)", letter]
        for k in candidates { if let id = maps.keyToId[k] { return (k, id) } }
        throw SectioningError.sectionRootNotFound(letter: letter)
    }
}
