import Accounting
import AccountingParsers
import Foundation

public enum EntryCompilerTransactionsLoader {
    public static func load(
        from project: EntryCompilerProject,
        timeZone: TimeZone,
        verbose: Bool = false,
        trace: Bool = true
    ) throws -> TransactionStore {
        let root = project.url(ProjectLayout.transactions)
        var txs: [Transaction] = []
        for url in try project.ecFileURLs(at: root) {
                let src = try project.readECSource(at: url)
                let parsed = try ECTransactionsReader(timeZone: timeZone).read(src, filePath: url.path)
                txs.append(contentsOf: parsed)

                if verbose {
                    fputs("  ✓ \(url.lastPathComponent): \(parsed.count) txn(s)\n", stderr)
                }
        }
        return try TransactionStore(txs)
    }

    public static func load(
        from project: EntryCompilerProject,
        timeZone: TimeZone,
        verbose: Bool = false,
        trace: Bool = true
    ) async throws -> TransactionStore {
        let root = project.url(ProjectLayout.transactions)
        let urls = try project.ecFileURLs(at: root)

        if urls.isEmpty {
            return try TransactionStore([])
        }

        let perFile: [[Transaction]] = try await withThrowingTaskGroup(
            of: [Transaction].self
        ) { group in
            for url in urls {
                group.addTask {
                    let src = try project.readECSource(at: url)
                    let parsed = try ECTransactionsReader(timeZone: timeZone).read(src, filePath: url.path)
                    if verbose {
                        fputs("  ✓ \(url.lastPathComponent): \(parsed.count) txn(s)\n", stderr)
                    }
                    return parsed
                }
            }

            var out: [[Transaction]] = []
            for try await tx in group {
                out.append(tx)
            }
            return out
        }

        var all: [Transaction] = []
        all.reserveCapacity(perFile.reduce(0) { $0 + $1.count })
        for txs in perFile {
            all.append(contentsOf: txs)
        }

        return try TransactionStore(all)
    }
}
