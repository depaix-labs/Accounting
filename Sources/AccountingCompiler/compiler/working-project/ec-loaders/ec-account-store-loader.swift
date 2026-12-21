import Accounting
import AccountingParsers
import Foundation
import IO
import Position

public enum AccountStoreLoader {
    /// Loads project-local account defs (currently parsed but not applied) and returns an AccountStore.
    /// Prefers a compiled RGS chart at: <project.config>/rgs.compiled.json
    public static func load(
        from project: EntryCompilerProject,
        settings: EntryCompilerSettings,
        verbose: Bool = false
    ) throws -> AccountStore {
        // 1) Prefer compiled chart if present — fast path, NO .ec parsing
        let compiledChartURL = project.url(
            ProjectLayout.chart(
                settings.aggregation.chartFind,
                version: settings.aggregation.chartVersion
            )
        )

        try project.require(compiledChartURL, capability: .read)
        if FileSystem.default.exists(compiledChartURL) {
            let data = try project.readData(at: compiledChartURL)
            let decoded = try JSONDecoder().decode(CompiledChart.self, from: data)
            let chart = try decoded.ensuringIndex(enrichNodes: true, strict: false)
            if verbose { fputs("  ✓ loaded compiled RGS chart (\(chart.nodes.count) nodes)\n", stderr) }

            // Build node-backed store (no project .ec parsing / override prints)
            return try AccountStore(chart: chart)
        }

        throw AccountStoreError.empty(
            at: Position(
                uncheckedFile: compiledChartURL.path,
                line: 0,
                column: 0
            )
        )
    }

    // Convenience shims for node-backed API only
    public static func load(using chart: CompiledChart) throws -> AccountStore {
        try AccountStore(chart: chart)
    }

    public static func load(using nodes: [RGSNode]) throws -> AccountStore {
        try AccountStore(nodes: nodes)
    }

    public static func empty() throws -> AccountStore {
        try AccountStore(nodes: [])
    }
}
