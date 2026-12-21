import Accounting
import AccountingCompiler
import Arguments
import Foundation
import IO
import Writers

enum DepreciationDetailMode: String, Sendable, ArgumentValue {
    case monthly
    case periods
    case full
}

enum DepreciationCommand: BoundArgumentCommand {
    static let name = "depreciation"

    static let children: [ArgumentCommandType] = [
        Write.self,
        Clean.self,
    ]

    struct Options: ArgumentGroup {
        @Group("project")
        var project: ProjectOptions

        @Flag(
            "verbose",
            short: "v"
        )
        var verbose: Bool

        @Opt(
            "detail",
            default: .monthly
        )
        var detail: DepreciationDetailMode

        @Opt(
            "tolerance",
            short: "t",
            default: Decimal(0)
        )
        var tolerance: Decimal

        init() {}
    }

    static func run(
        _ options: Options,
        invocation: ParsedInvocation
    ) async throws {
        let provided = URL(
            fileURLWithPath: options.project.resolvedPath,
            isDirectory: true
        )

        let root = EntryCompilerProject.findRoot(
            startingAt: provided
        ) ?? provided

        let report = try DepreciationAuditRunner.run(
            projectRoot: root,
            verbose: options.verbose,
            options: .init(
                granularity: .monthly,
                tolerance: options.tolerance,
                tolerateAggregateIntraQuarter: true
            )
        )

        let textOptions: DepreciationAuditTextOptions = {
            switch options.detail {
            case .monthly:
                return .init(
                    showPerYearAmounts: true,
                    showPerMonthAmounts: true,
                    showPerPeriodAmounts: false
                )

            case .periods:
                return .init(
                    showPerYearAmounts: true,
                    showPerMonthAmounts: true,
                    showPerPeriodAmounts: true
                )

            case .full:
                return .init(
                    showFailuresEvenIfCovered: true,
                    showPerYearAmounts: true,
                    showPerMonthAmounts: true,
                    showPerPeriodAmounts: true
                )
            }
        }()

        print(
            report.renderText(
                textOptions
            )
        )
    }

    struct Write: BoundArgumentCommand {
        static let name = "write"

        struct Options: ArgumentGroup {
            @Group("project")
            var project: ProjectOptions

            @Opt("month", help: "YYYY-MM. Default: the first month that lacks depreciation.")
            var month: String?

            @Flag("all", help: "Every month that lacks depreciation.")
            var all: Bool

            @Flag("replace", help: "Write depreciation.ec again in full instead of adding to it. Entry ids are kept.")
            var replace: Bool

            @Flag("abort", help: "Stop when a depreciation.ec already exists.")
            var abort: Bool

            @Flag("dry-run", short: "n", help: "Show the changes without writing them.")
            var dryRun: Bool

            @Opt("tolerance", default: Decimal(0))
            var tolerance: Decimal

            @Flag("backup", help: "Keep the old version of every changed file in archive/trash.")
            var backup: Bool

            @Flag("verbose", short: "v")
            var verbose: Bool

            init() {}
        }

        static func run(
            _ options: Options,
            invocation: ParsedInvocation
        ) async throws {
            guard !(options.replace && options.abort) else {
                throw EntryCompilerCLIError.validation("Use --replace or --abort, not both.")
            }
            guard !(options.all && options.month != nil) else {
                throw EntryCompilerCLIError.validation("Use --all or --month, not both.")
            }

            let start = URL(
                fileURLWithPath: options.project.resolvedPath,
                isDirectory: true
            )
            guard let root = EntryCompilerProject.findRoot(startingAt: start) else {
                throw EntryCompilerCLIError.validation(
                    "Could not locate project root starting at: \(start.path)"
                )
            }

            let settings = try EntryCompilerSettingsLoader.load(from: root)
            let compiled = try await EntryCompileDriver.compile(
                projectRoot: root,
                setting: .init(
                    entities: true,
                    accounts: true,
                    transactions: true,
                    entries: true,
                    assertion: false
                ),
                verbose: options.verbose
            )

            EntryPlaceholderCLIReporter.emit(entries: compiled.entries, verbose: options.verbose)

            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = settings.entry.defaultTimezone

            let months: DepreciationMonths
            if let month = options.month {
                months = .month(try parseDepreciationMonthStart(month, calendar: calendar))
            } else {
                months = options.all ? .all : .earliest
            }

            let plan = try DepreciationWriter.plan(
                compiled,
                project: EntryCompilerProject(root: root),
                months: months,
                mode: options.replace ? .replace : options.abort ? .create : .append,
                tolerance: options.tolerance,
                calendar: calendar,
                backup: options.backup
            )

            guard !plan.months.isEmpty else {
                print("No depreciation to write\(options.month.map { " for \($0)" } ?? "").")
                return
            }

            if options.dryRun {
                print(plan.diff(relativeTo: root))
                print("")
            } else {
                try plan.apply()
            }

            for month in plan.months {
                print("\(options.dryRun ? "Would write" : "Wrote") \(month.entries) entr\(month.entries == 1 ? "y" : "ies") for \(month.label).")
            }

            if options.dryRun {
                print("Dry run: nothing was written.")
            }
        }
    }

    struct Clean: BoundArgumentCommand {
        static let name = "clean"

        struct Options: ArgumentGroup {
            @Group("project")
            var project: ProjectOptions

            @Flag("all")
            var all: Bool

            @Opt("year")
            var year: Int?

            @Opt("month")
            var month: String?

            @Opt("from")
            var from: String?

            @Opt("to")
            var to: String?

            @Flag("dry-run", short: "n", help: "List the files without moving them.")
            var dryRun: Bool

            @Flag(
                "yes",
                short: "y"
            )
            var yes: Bool

            @Flag(
                "verbose",
                short: "v"
            )
            var verbose: Bool

            init() {}
        }

        static func run(
            _ options: Options,
            invocation: ParsedInvocation
        ) async throws {
            let selectedModes = [
                options.all,
                options.year != nil,
                options.month != nil,
                options.from != nil || options.to != nil,
            ]
            .filter { $0 }
            .count

            guard selectedModes == 1 else {
                throw EntryCompilerCLIError.validation(
                    "Choose exactly one scope: --all, --year, --month, or --from/--to."
                )
            }

            if let year = options.year,
               year < 1 {
                throw EntryCompilerCLIError.validation(
                    "--year must be a positive integer."
                )
            }

            let start = URL(
                fileURLWithPath: options.project.resolvedPath,
                isDirectory: true
            )

            guard let root = EntryCompilerProject.findRoot(
                startingAt: start
            ) else {
                throw EntryCompilerCLIError.validation(
                    "Could not locate project root starting at: \(start.path)"
                )
            }

            let entriesRoot = root
                .appendingPathComponent(
                    "entries",
                    isDirectory: true
                )

            let trashRoot = root
                .appendingPathComponent(
                    "archive",
                    isDirectory: true
                )
                .appendingPathComponent(
                    "trash",
                    isDirectory: true
                )

            let scope = try DepreciationCleanScope(
                all: options.all,
                year: options.year,
                month: options.month,
                from: options.from,
                to: options.to
            )

            let candidates = try collectDepreciationCleanCandidates(
                entriesRoot: entriesRoot,
                trashRoot: trashRoot,
                scope: scope
            )

            guard !candidates.isEmpty else {
                print("No matching depreciation.ec files found.")
                return
            }

            print("Depreciation clean")
            print("This only moves files literally named depreciation.ec under entries/.")
            print("No other files will be touched.")
            print("")
            print("Found \(candidates.count) file\(candidates.count == 1 ? "" : "s"):")
            print("")

            for candidate in candidates {
                print("  \(candidate.source.path)")
                print("    -> \(candidate.archiveDestination.path)")
            }

            if options.dryRun {
                print("")
                print("Dry run: nothing was moved.")
                return
            }

            if !options.yes {
                print("")
                print("Proceed and move these files to archive/trash? Type yes or no:", terminator: " ")

                let confirmed = readLine(strippingNewline: true)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased() == "yes"

                guard confirmed else {
                    print("Cancelled.")
                    return
                }
            }

            // All files move, or none.
            let result = StandardMutationAPI().apply(
                try StandardMutationAPI().plan(
                    candidates.map {
                        .move(
                            .init(
                                source: $0.source,
                                destination: makeUniqueArchiveDestination(desired: $0.archiveDestination),
                                createParentDirectories: true
                            )
                        )
                    }
                ),
                options: .init(failure: .rollback_applied)
            )

            guard result.status == .applied else {
                throw EntryCompilerCLIError.validation(
                    "Can't move \(result.failed?.target.path ?? "the files"): \(result.failed?.message ?? result.status.rawValue)."
                )
            }

            print("")
            print("Moved \(candidates.count) depreciation file\(candidates.count == 1 ? "" : "s").")
        }
    }
}

private struct DepreciationMonthKey: Comparable, Equatable {
    let year: Int
    let month: Int

    static func < (
        lhs: DepreciationMonthKey,
        rhs: DepreciationMonthKey
    ) -> Bool {
        if lhs.year != rhs.year {
            return lhs.year < rhs.year
        }

        return lhs.month < rhs.month
    }

    static func parse(
        _ raw: String,
        label: String
    ) throws -> DepreciationMonthKey {
        let parts = raw
            .split(separator: "-", maxSplits: 1)
            .map(String.init)

        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              (1...12).contains(month) else {
            throw EntryCompilerCLIError.validation(
                "Invalid \(label) value '\(raw)'. Use YYYY-MM."
            )
        }

        return DepreciationMonthKey(
            year: year,
            month: month
        )
    }
}

private func parseDepreciationMonthStart(
    _ raw: String,
    calendar: Calendar
) throws -> Date {
    let key = try DepreciationMonthKey.parse(
        raw,
        label: "--month"
    )

    guard let date = calendar.date(
        from: DateComponents(
            year: key.year,
            month: key.month,
            day: 1
        )
    ) else {
        throw EntryCompilerCLIError.validation(
            "Invalid --month \(raw). Use YYYY-MM."
        )
    }

    return date
}

private enum DepreciationCleanScope {
    case all
    case year(Int)
    case singleMonth(DepreciationMonthKey)
    case range(
        lower: DepreciationMonthKey?,
        upper: DepreciationMonthKey?
    )

    init(
        all: Bool,
        year: Int?,
        month: String?,
        from: String?,
        to: String?
    ) throws {
        if all {
            self = .all
            return
        }

        if let year {
            self = .year(year)
            return
        }

        if let month {
            self = .singleMonth(
                try DepreciationMonthKey.parse(
                    month,
                    label: "--month"
                )
            )
            return
        }

        let lower = try from.map {
            try DepreciationMonthKey.parse(
                $0,
                label: "--from"
            )
        }

        let upper = try to.map {
            try DepreciationMonthKey.parse(
                $0,
                label: "--to"
            )
        }

        if let lower,
           let upper,
           upper < lower {
            throw EntryCompilerCLIError.validation(
                "--to must be greater than or equal to --from."
            )
        }

        self = .range(
            lower: lower,
            upper: upper
        )
    }

    func matches(
        year: Int,
        month: Int
    ) -> Bool {
        let key = DepreciationMonthKey(
            year: year,
            month: month
        )

        switch self {
        case .all:
            return true

        case .year(let targetYear):
            return year == targetYear

        case .singleMonth(let target):
            return key == target

        case .range(let lower, let upper):
            if let lower,
               key < lower {
                return false
            }

            if let upper,
               key > upper {
                return false
            }

            return true
        }
    }
}

private struct DepreciationCleanCandidate: Comparable {
    let source: URL
    let archiveDestination: URL
    let year: Int
    let quarter: Int
    let month: Int

    static func < (
        lhs: DepreciationCleanCandidate,
        rhs: DepreciationCleanCandidate
    ) -> Bool {
        if lhs.year != rhs.year {
            return lhs.year < rhs.year
        }

        if lhs.month != rhs.month {
            return lhs.month < rhs.month
        }

        return lhs.source.path < rhs.source.path
    }
}

private func collectDepreciationCleanCandidates(
    entriesRoot: URL,
    trashRoot: URL,
    scope: DepreciationCleanScope
) throws -> [DepreciationCleanCandidate] {
    let fileManager = FileManager.default

    guard let enumerator = fileManager.enumerator(
        at: entriesRoot,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles]
    ) else {
        return []
    }

    let baseComponents = entriesRoot.standardizedFileURL.pathComponents
    var candidates: [DepreciationCleanCandidate] = []

    for case let fileURL as URL in enumerator {
        guard fileURL.lastPathComponent == "depreciation.ec" else {
            continue
        }

        let standardized = fileURL.standardizedFileURL
        let components = standardized.pathComponents

        guard components.count >= baseComponents.count else {
            continue
        }

        let relative = Array(
            components.dropFirst(baseComponents.count)
        )

        guard relative.count == 4,
              relative[3] == "depreciation.ec",
              let year = Int(relative[0]),
              let quarter = parseDepreciationQuarterDirectory(relative[1]),
              let month = Int(relative[2]),
              (1...4).contains(quarter),
              (1...12).contains(month),
              scope.matches(
                year: year,
                month: month
              ) else {
            continue
        }

        let expectedQuarter = ((month - 1) / 3) + 1
        guard quarter == expectedQuarter else {
            continue
        }

        let destination = trashRoot
            .appendingPathComponent(
                relative[0],
                isDirectory: true
            )
            .appendingPathComponent(
                relative[1],
                isDirectory: true
            )
            .appendingPathComponent(
                relative[2],
                isDirectory: true
            )
            .appendingPathComponent(
                relative[3],
                isDirectory: false
            )

        candidates.append(
            DepreciationCleanCandidate(
                source: standardized,
                archiveDestination: destination.standardizedFileURL,
                year: year,
                quarter: quarter,
                month: month
            )
        )
    }

    return candidates.sorted()
}

private func parseDepreciationQuarterDirectory(
    _ value: String
) -> Int? {
    if value.lowercased().hasPrefix("q") {
        return Int(value.dropFirst())
    }

    return Int(value)
}

private func makeUniqueArchiveDestination(
    desired: URL
) -> URL {
    guard FileSystem.default.exists(desired) else {
        return desired
    }

    let directory = desired.deletingLastPathComponent()
    let base = desired.deletingPathExtension().lastPathComponent
    let ext = desired.pathExtension
    let timestamp = archiveTimestampString()

    var attempt = 0

    while true {
        let suffix = attempt == 0
            ? "-\(timestamp)"
            : "-\(timestamp)-\(attempt)"

        var candidate = directory.appendingPathComponent(
            base + suffix,
            isDirectory: false
        )

        if !ext.isEmpty {
            candidate = candidate.appendingPathExtension(
                ext
            )
        }

        if !FileSystem.default.exists(candidate) {
            return candidate
        }

        attempt += 1
    }
}

private func archiveTimestampString() -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyyMMdd-HHmmss"
    return formatter.string(
        from: Date()
    )
}
