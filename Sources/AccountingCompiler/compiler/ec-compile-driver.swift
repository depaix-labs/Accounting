import Accounting
import Foundation

public func vprint(_ verbose: Bool, _ s: String) {
    guard verbose else { return }
    FileHandle.standardError.write(Data((s + "\n").utf8))
}

public struct CompileDriveSetting {
    public let entities: Bool
    public let accounts: Bool
    public let transactions: Bool
    public let entries: Bool
    /// Whether entries are linked. It needs all of the above; an editor leaves it out, because
    /// entries that are being written aren't balanced yet.
    public let linking: Bool
    public let loc_trace: Bool

    public init(
        entities: Bool = true,
        accounts: Bool = true,
        transactions: Bool = true,
        entries: Bool = true,
        linking: Bool = true,
        loc_trace: Bool = true
    ) {
        self.entities = entities
        self.accounts = accounts
        self.transactions = transactions
        self.entries = entries
        self.linking = linking && entities && accounts && transactions && entries
        self.loc_trace = loc_trace
    }
}

public struct EntryCompileDriver {
    public struct Result: Sendable {
        public let entities: EntityStore
        public let accounts: AccountStore
        public let transactions: TransactionStore
        public let entries: [Entry]
        /// Empty when the setting leaves out linking.
        public let linked: [LinkedEntry]
        /// Empty when the setting leaves out linking.
        public let changes: [LinkedChange]
        /// Empty when the setting leaves out linking.
        public let issues: [LinkedIssue]
        public let profitSplit: ProfitSplitRule
        /// From the checks in the settings; an error is thrown instead.
        public let warnings: [CompileWarning]

        public init(
            entities: EntityStore,
            accounts: AccountStore,
            transactions: TransactionStore,
            entries: [Entry],
            linked: [LinkedEntry],
            changes: [LinkedChange] = [],
            issues: [LinkedIssue] = [],
            profitSplit: ProfitSplitRule = .by_date,
            warnings: [CompileWarning] = []
        ) {
            self.entities = entities
            self.accounts = accounts
            self.transactions = transactions
            self.entries = entries
            self.linked = linked
            self.changes = changes
            self.issues = issues
            self.profitSplit = profitSplit
            self.warnings = warnings
        }
    }

    public static func compile(
        project: EntryCompilerProject,
        setting: CompileDriveSetting = CompileDriveSetting(),
        verbose: Bool = false
    ) throws -> Result {
        vprint(verbose, "▶ Settings …")
        let settings  = try EntryCompilerSettingsLoader.load(
            from: project,
            trace: setting.loc_trace
        )
        let defaultTZ = settings.entry.defaultTimezone
        vprint(verbose, "  ✓ default timezone = \(defaultTZ.identifier)")

        var entities: EntityStore           = EntityStore([:])
        var accounts: AccountStore          = try AccountStore(nodes: [])
        var transactions: TransactionStore  = try TransactionStore([])
        var entries: [Entry]                = []
        var linked: [LinkedEntry]         = []
        var changes: [LinkedChange]         = []
        var issues: [LinkedIssue]           = []

        if setting.entities {
            vprint(verbose, "▶ Entities …")
            entities = try EntityStoreLoader.load(
                from: project,
                settings: settings,
                verbose: verbose,
                trace: setting.loc_trace
            )
            vprint(verbose, "  ✓ \(entities.byFull.count) entities")
        }

        if setting.accounts {
            vprint(verbose, "▶ Accounts …")
            accounts = try AccountStoreLoader.load(
                from: project,
                settings: settings,
                verbose: verbose
            )
            vprint(verbose, "  ✓ \(accounts.count) accounts")
        }

        if setting.transactions {
            vprint(verbose, "▶ Transactions …")
            transactions = try EntryCompilerTransactionsLoader.load(
                from: project,
                timeZone: settings.entry.defaultTimezone,
                verbose: verbose,
                trace: setting.loc_trace
            )
            vprint(verbose, "  ✓ \(transactions.count) transactions")
        }

        if setting.entries {
            vprint(verbose, "▶ Entries …")
            entries = try EntryCompilerEntriesLoader.load(
                from: project,
                settings: settings,
                allowCollisions: false,
                onCollision: nil,
                trace: setting.loc_trace,

                verbose: verbose
            )
            vprint(verbose, "  ✓ \(entries.count) entries")
        }

        if setting.linking {
            vprint(verbose, "▶ Linking …")
            linked = try EntryLinker(
                entities: entities,
                accounts: accounts,
                transactions: transactions,
                settings: settings
            )
            .link(entries)
            try entities.assertCollapsedOwnersUnused(
                in: linked,
                timeZone: defaultTZ
            )
            vprint(verbose, "  ✓ \(linked.count) linked entries")

            (changes, issues) = try RecordLinker(
                entities: entities,
                transactions: transactions,
                entries: entries
            )
            .link(
                changes: ChangesLoader.load(from: project, timeZone: defaultTZ),
                issues: IssuesLoader.load(from: project, timeZone: defaultTZ)
            )
            vprint(verbose, "  ✓ \(changes.count) changes, \(issues.count) issues")
        }

        return .init(
            entities: entities,
            accounts: accounts,
            transactions: transactions,
            entries: entries,
            linked: linked,
            changes: changes,
            issues: issues,
            profitSplit: settings.statementData?.equity?.profitSplit ?? .by_date,
            warnings: try checks(linked, settings: settings)
        )
    }
}

extension EntryCompileDriver {
    // async overload for parallel perf
    public static func compile(
        project: EntryCompilerProject,
        setting: CompileDriveSetting = CompileDriveSetting(),
        verbose: Bool = false
    ) async throws -> Result {
        vprint(verbose, "▶ Settings …")
        let settings  = try EntryCompilerSettingsLoader.load(
            from: project,
            trace: setting.loc_trace
        )
        let defaultTZ = settings.entry.defaultTimezone
        vprint(verbose, "  ✓ default timezone = \(defaultTZ.identifier)")

        var entities: EntityStore           = EntityStore([:])
        var accounts: AccountStore          = try AccountStore(nodes: [])
        var transactions: TransactionStore  = try TransactionStore([])
        var entries: [Entry]                = []
        var linked: [LinkedEntry]         = []
        var changes: [LinkedChange]         = []
        var issues: [LinkedIssue]           = []

        if setting.entities {
            vprint(verbose, "▶ Entities …")
            entities = try await EntityStoreLoader.load(
                from: project,
                settings: settings,
                verbose: verbose,
                trace: setting.loc_trace,
            )
            vprint(verbose, "  ✓ \(entities.byFull.count) entities")
        }

        if setting.accounts {
            vprint(verbose, "▶ Accounts …")
            // async AccountStoreLoader just forwards to sync, but gives you a consistent await call
            accounts = try AccountStoreLoader.load(
                from: project,
                settings: settings,
                verbose: verbose
            )
            vprint(verbose, "  ✓ \(accounts.count) accounts")
        }

        if setting.transactions {
            vprint(verbose, "▶ Transactions …")
            transactions = try await EntryCompilerTransactionsLoader.load(
                from: project,
                timeZone: settings.entry.defaultTimezone,
                verbose: verbose,
                trace: setting.loc_trace
            )
            vprint(verbose, "  ✓ \(transactions.count) transactions")
        }

        if setting.entries {
            vprint(verbose, "▶ Entries …")
            entries = try await EntryCompilerEntriesLoader.load(
                from: project,
                settings: settings,
                allowCollisions: false,
                onCollision: nil,
                trace: setting.loc_trace,

                verbose: verbose
            )
            vprint(verbose, "  ✓ \(entries.count) entries")
        }

        if setting.linking {
            vprint(verbose, "▶ Linking …")
            linked = try EntryLinker(
                entities: entities,
                accounts: accounts,
                transactions: transactions,
                settings: settings
            )
            .link(entries)
            try entities.assertCollapsedOwnersUnused(
                in: linked,
                timeZone: defaultTZ
            )
            vprint(verbose, "  ✓ \(linked.count) linked entries")

            (changes, issues) = try RecordLinker(
                entities: entities,
                transactions: transactions,
                entries: entries
            )
            .link(
                changes: ChangesLoader.load(from: project, timeZone: defaultTZ),
                issues: IssuesLoader.load(from: project, timeZone: defaultTZ)
            )
            vprint(verbose, "  ✓ \(changes.count) changes, \(issues.count) issues")
        }

        return .init(
            entities: entities,
            accounts: accounts,
            transactions: transactions,
            entries: entries,
            linked: linked,
            changes: changes,
            issues: issues,
            profitSplit: settings.statementData?.equity?.profitSplit ?? .by_date,
            warnings: try checks(linked, settings: settings)
        )
    }
}

extension EntryCompileDriver {
    /// The checks of the settings over the linked entries: warnings, or an error at `error`.
    public static func checks(
        _ linked: [LinkedEntry],
        settings: EntryCompilerSettings
    ) throws -> [CompileWarning] {
        let zero = settings.checks.zeroAmounts == .allow ? [] : CompileWarning.zeroAmounts(in: linked)
        if settings.checks.zeroAmounts == .error, !zero.isEmpty {
            throw CompileWarningsError(warnings: zero)
        }
        return zero
    }
}
