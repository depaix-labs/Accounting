import Foundation

import Foundation

/// Minimal builder for a node-backed AccountStore.
/// Prefer `useChart(_:)` so identifier lookups are enabled.
public struct AccountStoreBuilder {
    private var chart: CompiledChart?
    private var nodesOnly: [RGSNode] = []

    public init() {}

    /// Use a compiled chart (nodes + identifier index). Preferred.
    public mutating func useChart(_ chart: CompiledChart) {
        self.chart = chart
        self.nodesOnly = [] // clear nodes-only if present
    }

    /// Fallback: use a plain node list (identifier lookups disabled).
    public mutating func useNodes(_ nodes: [RGSNode]) {
        self.nodesOnly = nodes
        self.chart = nil
    }

    // Legacy override API (RGSAccount/AccountDef) removed for node-backed store.
    // If you still need project-level presentation overrides, model them separately
    // (e.g., a PresentationOverrides map keyed by code) and apply during rendering.

    public func freeze() throws -> AccountStore {
        if let c = chart {
            return try AccountStore(chart: c)
        } else if !nodesOnly.isEmpty {
            return try AccountStore(nodes: nodesOnly)
        } else {
            throw AccountStoreError.empty(at: nil)
        }
    }
}
