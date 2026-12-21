import Accounting
import Foundation
import Readers

extension TaxonomyProber {
    public static func loadCompiledChart(
        from chartFile: String
    ) throws -> CompiledChart {
        let chartURL = try TaxonomyShared.urlFromStringOrPath(chartFile)
        let data = try DataFileReader(chartURL).read().data

        let decoder = JSONDecoder()
        return try decoder.decode(
            CompiledChart.self,
            from: data
        )
    }
}
