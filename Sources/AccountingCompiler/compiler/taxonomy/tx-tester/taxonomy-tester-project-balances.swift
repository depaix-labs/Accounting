import Accounting
import Foundation

extension TaxonomyTester {
    public static func projectBalances(
        projectRoot: String
    ) throws -> [String: Decimal] {
        let rootURL = URL(
            fileURLWithPath: projectRoot,
            isDirectory: true
        )

        let compileResult = try EntryCompileDriver.compile(
            projectRoot: rootURL,
            setting: .init(
                entities: true,
                accounts: true,
                transactions: true,
                entries: true,
                assertion: true,
                loc_trace: false
            ),
            verbose: false
        )

        let rows = trialBalance(compileResult.resolved)

        var balances: [String: Decimal] = [:]
        balances.reserveCapacity(rows.count)

        for row in rows {
            let net = row.net
            guard net != 0 else {
                continue
            }

            balances[row.accountCode] = net
        }

        return balances
    }
}

extension TaxonomyTester {
    public static func conceptsByCode(
        mappings: [TaxonomyCanonicalResolvedMapping]
    ) -> [String: Set<String>] {
        var out: [String: Set<String>] = [:]

        for mapping in mappings {
            out[mapping.matchedCode, default: []].insert(mapping.targetConcept)
        }

        return out
    }
}
