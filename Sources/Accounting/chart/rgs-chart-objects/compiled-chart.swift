import Foundation
import plate

public struct CompiledChart: Sendable, Codable {
    public let name: String                    // "RGS-DutchGAAP-2025 (v3.8)"
    public let version: ChartVersion           // 3.8
    public let nodes: [RGSNode]                // leaf + intermediate + whatever you want (even just leaves)
    public let index: RGSIndex?
    /// What is derived from this chart (lookup tables, groupings, the enriched index), made once and
    /// shared by every copy: a chart never changes, and each period used to derive them again.
    public let derived: ChartDerivations

    internal init(
        name: String,                    // "RGS-DutchGAAP-2025 (v3.8)",
        version: ChartVersion,           // 3.8,
        nodes: [RGSNode],                // leaf + intermediate + whatever you want (even just leaves),
        index: RGSIndex? = nil
    ) {
        self.name = name
        self.version = version
        self.nodes = nodes
        self.index = index
        self.derived = ChartDerivations()
    }

    public init(
        name: String,
        version: ChartVersion,           
        nodes: [RGSNode]
    ) throws {
        let unindexedChart = CompiledChart(name: name, version: version, nodes: nodes, index: nil)
        let indexed = try unindexedChart.ensuringIndex()
        self = indexed
    }

    /// Derived indexes are reusable for ordinary lookups. Explicit strict or
    /// enrichment requests must rebuild from authoritative nodes.
    public func ensuringIndex(enrichNodes: Bool = false, strict: Bool = false) throws -> CompiledChart {
        if index != nil && !enrichNodes && !strict { return self }
        // Rebuilt from the nodes, never from an existing index; once per chart, as the nodes don't change.
        return try derived.value("ensuringIndex.\(enrichNodes).\(strict)") {
            try rebuildingIndex(enrichNodes: enrichNodes, strict: strict)
        }
    }

    private func rebuildingIndex(enrichNodes: Bool, strict: Bool) throws -> CompiledChart {

        // Build index (optionally enrich nodes)
        let (builtIndex, enrichedNodes) = try RGSIndex.build(from: nodes, enrichNodes: enrichNodes, strict: strict)

        // If builder returned enriched nodes, use them; otherwise keep original nodes
        let finalNodes = enrichedNodes ?? nodes

        return CompiledChart(name: name, version: version, nodes: finalNodes, index: builtIndex)
    }

    private enum CodingKeys: String, CodingKey {
        case name, version, nodes, index
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let name = try values.decode(String.self, forKey: .name)
        let version = try values.decode(ChartVersion.self, forKey: .version)
        let nodes = try values.decode([RGSNode].self, forKey: .nodes)

        // `index` is serialized for compatibility but remains derived data.
        // Never trust a persisted cache over the decoded chart nodes.
        self = try CompiledChart(name: name, version: version, nodes: nodes)
    }
}

/// Values derived from one chart, by key. Each is made by the first caller and kept; a race at most
/// makes one twice. Derived from immutable nodes, so it is never stale.
public final class ChartDerivations: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: any Sendable] = [:]

    public init() {}

    public func value<T: Sendable>(_ key: String, _ make: () throws -> T) rethrows -> T {
        lock.lock()
        if let found = values[key] as? T {
            lock.unlock()
            return found
        }
        lock.unlock()
        let made = try make()
        lock.lock()
        defer { lock.unlock() }
        values[key] = made
        return made
    }
}
