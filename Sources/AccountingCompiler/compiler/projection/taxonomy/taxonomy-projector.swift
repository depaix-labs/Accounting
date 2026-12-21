import Accounting
import Foundation

public enum TaxonomyProjector {
    public static func projectCompile(
        _ output: NativeCompileOutput,
        profile: String,
        presentation: [String]
    ) throws -> TaxonomyCompileProjectionOutput {
        let sourceProfile = try resolveProfile(profile)
        let source = sourceProfile.data.applying(
            overrides: .init(
                wantedPresentations: presentation.isEmpty ? nil : presentation
            )
        )

        let bootstrap = try TaxonomyLoader.load(
            config: .init(
                source: source,
                wantedPresentations: source.wantedPresentations,
                labelHrefs: source.labelHrefs
            )
        )

        let mappingZIPURL = try TaxonomyShared.urlFromStringOrPath(
            source.mappingZIP
        )
        let mappingZIPData = try TaxonomyLoader.fetchData(
            from: mappingZIPURL
        )
        let mappingZIPFileURL = try TaxonomyLoader.writeTempFile(
            data: mappingZIPData,
            suffix: "zip"
        )
        defer {
            try? FileManager.default.removeItem(at: mappingZIPFileURL)
        }

        let balances = TaxonomyBalanceSourceBuilder.compileBalances(
            from: output
        )

        let loadedMapping = try TaxonomyLoader.loadGenericMapping(
            zipFileURL: mappingZIPFileURL,
            taxonomy: bootstrap
        )

        let accountLookup = TaxonomyProjection.makeAccountLookup(
            identifiers: Array(balances.keys),
            codes: Array(balances.keys)
        )

        let canonicalMappingsRaw = TaxonomyProjection.canonicalizeMappings(
            loadedMapping.resolvedMappings,
            lookup: accountLookup
        )

        let normalization = TaxonomySourceNormalizer.normalizeCanonicalMappings(
            canonicalMappingsRaw,
            chart: output.chart
        )

        let canonicalMappings = normalization.kept

        let nodeMappings = TaxonomySourceNormalizer.normalizeMappingsToNodeIds(
            canonicalMappings,
            chart: output.chart
        )

        let factsByKey = TaxonomyProjection.compileMappedFactsFromNodeMappings(
            mappings: nodeMappings,
            chart: output.chart,
            rgsBalances: balances
        )

        let factsByConcept = TaxonomyProjection.groupMappedFactsByConceptKeepingDimensions(
            factsByKey
        )

        let flattenedFacts = TaxonomyProjection.projectMappedFactsToConceptFacts(
            factsByKey
        )

        let diagnostics = TaxonomyProjectionDiagnosticsBuilder.build(
            bootstrap: bootstrap,
            genericMapping: loadedMapping,
            presentation: presentation,
            currentBalances: balances,
            canonicalMappings: canonicalMappings
        )

        return .init(
            profile: profile,
            bootstrap: bootstrap,
            resolvedMappings: loadedMapping.resolvedMappings,
            canonicalMappings: canonicalMappings,
            balances: balances,
            factsByKey: factsByKey,
            factsByConcept: factsByConcept,
            flattenedFacts: flattenedFacts,
            diagnostics: diagnostics
        )
    }

    public static func projectPeriod(
        _ output: NativePeriodCompileOutput,
        profile: String,
        presentation: [String]
    ) throws -> TaxonomyPeriodProjectionOutput {
        let sourceProfile = try resolveProfile(profile)
        let source = sourceProfile.data.applying(
            overrides: .init(
                wantedPresentations: presentation.isEmpty ? nil : presentation
            )
        )

        let bootstrap = try TaxonomyLoader.load(
            config: .init(
                source: source,
                wantedPresentations: source.wantedPresentations,
                labelHrefs: source.labelHrefs
            )
        )

        let mappingZIPURL = try TaxonomyShared.urlFromStringOrPath(
            source.mappingZIP
        )
        let mappingZIPData = try TaxonomyLoader.fetchData(
            from: mappingZIPURL
        )
        let mappingZIPFileURL = try TaxonomyLoader.writeTempFile(
            data: mappingZIPData,
            suffix: "zip"
        )
        defer {
            try? FileManager.default.removeItem(at: mappingZIPFileURL)
        }

        let loadedMapping = try TaxonomyLoader.loadGenericMapping(
            zipFileURL: mappingZIPFileURL,
            taxonomy: bootstrap
        )

        let currentBalances = TaxonomyBalanceSourceBuilder.currentPeriodBalances(
            from: output
        )

        let accountLookup = TaxonomyProjection.makeAccountLookup(
            identifiers: Array(currentBalances.keys),
            codes: Array(currentBalances.keys)
        )

        let canonicalMappingsRaw = TaxonomyProjection.canonicalizeMappings(
            loadedMapping.resolvedMappings,
            lookup: accountLookup
        )

        let normalization = TaxonomySourceNormalizer.normalizeCanonicalMappings(
            canonicalMappingsRaw,
            chart: output.chart
        )

        let canonicalMappings = normalization.kept

        let nodeMappings = TaxonomySourceNormalizer.normalizeMappingsToNodeIds(
            canonicalMappings,
            chart: output.chart
        )

        let currentFactsByKey = TaxonomyProjection.compileMappedFactsFromNodeMappings(
            mappings: nodeMappings,
            chart: output.chart,
            rgsBalances: currentBalances
        )

        let currentFactsByConcept = TaxonomyProjection.groupMappedFactsByConceptKeepingDimensions(
            currentFactsByKey
        )

        let currentFlattenedFacts = TaxonomyProjection.projectMappedFactsToConceptFacts(
            currentFactsByKey
        )

        let diagnostics = TaxonomyProjectionDiagnosticsBuilder.build(
            bootstrap: bootstrap,
            genericMapping: loadedMapping,
            presentation: presentation,
            currentBalances: currentBalances,
            canonicalMappings: canonicalMappings
        )

        let previousBalances = TaxonomyBalanceSourceBuilder.previousPeriodBalances(
            from: output
        )

        let previousFactsByKey = previousBalances.map { balances in
            TaxonomyProjection.compileMappedFactsFromNodeMappings(
                mappings: nodeMappings,
                chart: output.chart,
                rgsBalances: balances
            )
        }

        let previousFactsByConcept = previousFactsByKey.map {
            TaxonomyProjection.groupMappedFactsByConceptKeepingDimensions($0)
        }

        let previousFlattenedFacts = previousFactsByKey.map {
            TaxonomyProjection.projectMappedFactsToConceptFacts($0)
        }

        return .init(
            profile: profile,
            bootstrap: bootstrap,
            resolvedMappings: loadedMapping.resolvedMappings,
            canonicalMappings: canonicalMappings,
            currentBalances: currentBalances,
            currentFactsByKey: currentFactsByKey,
            currentFactsByConcept: currentFactsByConcept,
            currentFlattenedFacts: currentFlattenedFacts,
            previousBalances: previousBalances,
            previousFactsByKey: previousFactsByKey,
            previousFactsByConcept: previousFactsByConcept,
            previousFlattenedFacts: previousFlattenedFacts,
            currentRange: output.assembled.current.range,
            previousRange: output.assembled.previous?.range,
            diagnostics: diagnostics
        )
    }

    private static func resolveProfile(
        _ raw: String
    ) throws -> TaxonomySourceProfile {
        guard let profile = TaxonomySourceProfile(rawValue: raw) else {
            throw TaxonomyProjectionError.invalidProfile(raw)
        }
        return profile
    }
}

public enum TaxonomyProjectionError: LocalizedError, Sendable {
    case invalidProfile(String)

    public var errorDescription: String? {
        switch self {
        case .invalidProfile(let raw):
            return "Invalid taxonomy profile '\(raw)'."
        }
    }
}
