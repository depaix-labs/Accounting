import Accounting
import AccountingParsers
import Foundation
import IO
import Readers
import Writers

/// Which months to write depreciation for.
public enum DepreciationMonths: Sendable, Equatable {
    /// The first month that lacks depreciation.
    case earliest
    case all
    /// The month containing this date.
    case month(Date)
}

/// How to treat a `depreciation.ec` that is already there.
public enum DepreciationWriteMode: Sendable, Equatable {
    /// Keep its entries and add what is missing.
    case append
    /// Write the whole month again. Entry ids are kept; a file with entries written by hand is refused.
    case replace
    /// Only create new files.
    case create
}

public enum DepreciationWriteError: LocalizedError, Sendable, Equatable {
    case fileExists(String)
    case handwritten(file: String, ids: [Int?])
    case failed(file: String, reason: String, undone: Bool)

    public var errorDescription: String? {
        switch self {
        case .fileExists(let file):
            "\(file) already exists. Leave out --abort to add to it."

        case .handwritten(let file, let ids):
            "\(file) has entries that weren't generated (\(ids.map { $0.map(String.init) ?? "no id" }.joined(separator: ", "))), so it can't be replaced. Move them to another file first."

        case .failed(let file, let reason, let undone):
            "Can't write \(file): \(reason). " + (undone ? "Nothing was changed." : "Some files were already written; check them with git.")
        }
    }
}

/// Everything a write is going to do. Nothing changes until `apply()`.
public struct DepreciationWritePlan: Sendable {
    public struct Month: Sendable, Equatable {
        /// `2026-04`
        public let label: String
        public let file: URL
        public let entries: Int
    }

    public let months: [Month]
    private let mutations: StandardMutationPlan?

    public var entryCount: Int {
        months.reduce(0) {
            $0 + $1.entries
        }
    }

    /// The changes as a diff, with paths relative to `root`.
    public func diff(
        relativeTo root: URL
    ) -> String {
        mutations?.diffPreview(contextLineCount: 1) { mutation in
            let base = root.standardizedFileURL.path + "/"
            let path = mutation.target.path
            return path.hasPrefix(base) ? String(path.dropFirst(base.count)) : path
        }.text ?? ""
    }

    /// Writes all months, or none: when one fails, the others are undone.
    public func apply() throws {
        guard let mutations else {
            return
        }

        let result = StandardMutationAPI().apply(
            mutations,
            options: .init(failure: .rollback_applied)
        )

        guard result.status == .applied else {
            throw DepreciationWriteError.failed(
                file: result.failed?.target.path ?? "the depreciation entries",
                reason: result.failed?.message ?? result.status.rawValue,
                undone: result.status == .rolled_back || result.status == .failed
            )
        }
    }

    fileprivate init(
        months: [Month],
        changes: [StandardMutationEntry]
    ) throws {
        self.months = months
        self.mutations = changes.isEmpty ? nil : try StandardMutationAPI().plan(changes)
    }
}

public enum DepreciationWriter {
    /// The stem of every generated file: `depreciation.ec`.
    public static let filename = "depreciation"

    /// Plans the depreciation entries that the books lack.
    /// `calendar` has to be in the time zone of the project's settings: it decides the dates.
    /// `backup` keeps the old version of a changed file in `archive/trash`. It can't stay under
    /// `entries`: every `.ec` file there counts.
    public static func plan(
        _ result: EntryCompileDriver.Result,
        project: EntryCompilerProject,
        months selection: DepreciationMonths,
        mode: DepreciationWriteMode,
        tolerance: Decimal,
        calendar: Calendar,
        backup: Bool = false
    ) throws -> DepreciationWritePlan {
        var targets = months(
            selection,
            missing: try audit(result, result.resolved, selection, tolerance, calendar),
            calendar: calendar
        )

        var generated: [Date: GeneratedFile] = [:]

        if mode == .replace {
            if selection == .all {
                targets = Set(targets)
                    .union(try existingMonths(in: project, calendar: calendar))
                    .sorted()
            }

            for month in targets {
                generated[month] = try GeneratedFile(
                    at: file(for: month, in: project, calendar: calendar),
                    project: project,
                    entities: result.entities,
                    calendar: calendar
                )
            }
        }

        // When a file is replaced its own entries don't count, so its month is calculated in full.
        let replaced = Set(generated.values.flatMap(\.ids.values))
        let report = try audit(
            result,
            result.resolved.filter { entry in
                entry.id.map { !replaced.contains($0) } ?? true
            },
            selection,
            tolerance,
            calendar
        )
        let entities = try DepreciationResolutionPass.run(
            on: result.entities,
            using: result.accounts
        )

        var nextID = (result.entries.compactMap(\.id).max() ?? 0) + 1
        var planned: [DepreciationWritePlan.Month] = []
        var changes: [StandardMutationEntry] = []

        let stamp = String(Int(Date().timeIntervalSince1970))

        for month in targets {
            let label = monthLabel(month, calendar: calendar)
            let target = try file(for: month, in: project, calendar: calendar)

            let entries = report.items.compactMap { item -> String? in
                let missing = AccountingMoney.round(item.expected - item.actual)

                guard item.coverage == .none,
                      missing > tolerance,
                      DepreciationPostingWindow.belongsToMonth(item, monthStart: month, calendar: calendar),
                      let config = entities.byFull[item.entity]?.depreciation else {
                    return nil
                }

                let id: Int
                if let known = generated[month]?.ids[item.entity] {
                    id = known
                } else {
                    id = nextID
                    nextID += 1
                }

                return entry(
                    id: id,
                    entity: item.entity,
                    config: config,
                    amount: missing,
                    date: DepreciationPostingWindow.postingDate(for: item, calendar: calendar),
                    month: label,
                    timeZone: calendar.timeZone
                )
            }

            guard !entries.isEmpty else {
                continue
            }

            let existing = try TextFileReader(target).read(
                options: .init(missingFilePolicy: .returnEmpty)
            ).text
            let block = """
            // AUTOGENERATED by ec depreciation write for \(label)

            \(entries.joined(separator: "\n\n"))

            """
            let content: String

            switch mode {
            case .create where !existing.isEmpty:
                throw DepreciationWriteError.fileExists(target.path)

            case .append where !existing.isEmpty:
                content = existing.trimmingCharacters(in: .newlines) + "\n\n" + block

            case .create, .append, .replace:
                content = block
            }

            guard content != existing else {
                continue
            }

            planned.append(
                .init(
                    label: label,
                    file: target,
                    entries: entries.count
                )
            )
            if backup, !existing.isEmpty {
                changes.append(
                    .create_text(
                        .init(
                            target: try archiveURL(for: target, in: project, stamp: stamp),
                            content: existing
                        )
                    )
                )
            }
            changes.append(
                .replace_text(
                    .init(
                        target: target,
                        content: content,
                        policy: .upsert,
                        options: .overwriteWithoutBackup
                    )
                )
            )
        }

        return try DepreciationWritePlan(
            months: planned,
            changes: changes
        )
    }
}

private extension DepreciationWriter {
    static func audit(
        _ result: EntryCompileDriver.Result,
        _ entries: [ResolvedEntry],
        _ selection: DepreciationMonths,
        _ tolerance: Decimal,
        _ calendar: Calendar
    ) throws -> DepreciationAuditReport {
        // A named month sets the horizon, also when the books are still empty.
        // Otherwise it is the end of the books, whatever is being replaced.
        let through: Date
        if case .month(let month) = selection {
            through = DepreciationAuditHorizon.endOfMonth(containing: month, calendar: calendar)
        } else {
            through = try DepreciationAuditHorizon.endOfMonth(using: result.resolved, calendar: calendar)
        }

        return try DepreciationAuditRunner.run(
            entities: result.entities,
            accounts: result.accounts,
            resolvedEntries: entries,
            through: through,
            options: .init(
                granularity: .monthly,
                tolerance: tolerance,
                tolerateAggregateIntraQuarter: true,
                calendar: calendar
            )
        )
    }

    static func months(
        _ selection: DepreciationMonths,
        missing report: DepreciationAuditReport,
        calendar: Calendar
    ) -> [Date] {
        if case .month(let month) = selection {
            return [
                DepreciationPostingWindow.monthStart(for: month, calendar: calendar),
            ]
        }

        let missing = Set(
            report.items
                .filter { $0.coverage == .none && $0.expected > $0.actual }
                .map { DepreciationPostingWindow.postingMonthStart(for: $0, calendar: calendar) }
        ).sorted()

        return selection == .all ? missing : Array(missing.prefix(1))
    }

    static func file(
        for month: Date,
        in project: EntryCompilerProject,
        calendar: Calendar
    ) throws -> URL {
        project.url(
            try ProjectLayout.entry(
                filename,
                in: EntrySourcePeriod(containing: month, calendar: calendar)
            )
        )
    }

    static func archiveURL(
        for file: URL,
        in project: EntryCompilerProject,
        stamp: String
    ) throws -> URL {
        project.url(
            try ProjectLayout.entry(
                "\(filename)-\(stamp)",
                in: inferEntrySourcePeriod(from: file.path),
                archived: true
            )
        )
    }

    static func existingMonths(
        in project: EntryCompilerProject,
        calendar: Calendar
    ) throws -> [Date] {
        try project.ecFileURLs(at: project.url(ProjectLayout.entries))
            .filter { $0.lastPathComponent == "\(filename).ec" }
            .compactMap { url in
                guard let place = try? inferEntrySourcePeriod(from: url.path) else {
                    return nil
                }
                return calendar.date(
                    from: DateComponents(year: place.year, month: place.month, day: 1)
                )
            }
    }

    static func monthLabel(
        _ month: Date,
        calendar: Calendar
    ) -> String {
        String(localDateString(month, timeZone: calendar.timeZone).prefix(7))
    }

    static func entry(
        id: Int,
        entity: EntityKey,
        config: DepreciationConfig,
        amount: Decimal,
        date: Date,
        month: String,
        timeZone: TimeZone
    ) -> String {
        let name = entity.identifier(displaying: .fullchain)
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.minimumIntegerDigits = 1
        let money = formatter.string(from: amount as NSDecimalNumber) ?? "\(amount)"

        return """
        entry {
            id = \(id)

            date = \(localDateString(date, timeZone: timeZone))

            sort adjusting

            details {
                Depreciation \(name) \(month)
                Auto-generated
            }

            for (\(name)) in (\(config.account.code)) {
                debit = \(money)
            }

            for (\(name)) in (\(config.contra.code)) {
                credit = \(money)
            }
        }
        """
    }
}

/// The entries of an existing `depreciation.ec`, which are all generated.
private struct GeneratedFile {
    let ids: [EntityKey: Int]

    init(
        at url: URL,
        project: EntryCompilerProject,
        entities: EntityStore,
        calendar: Calendar
    ) throws {
        guard FileSystem.default.exists(url) else {
            self.ids = [:]
            return
        }

        var lexer = EntryCompilerLexer(
            source: try project.readECSource(at: url),
            flavor: .entries
        )
        let prepared = try lexer.prepareTokenStream(
            trace: false,
            filePath: url.path
        )
        let entries = try EntryCompilerEntriesParser(
            tokens: prepared.tokens,
            defaultTimeZone: calendar.timeZone,
            fileURL: url,
            lineMap: prepared.lineMap,
            spanMap: prepared.spanMap
        ).parseEntries()

        let handwritten = entries.filter {
            $0.details?.lowercased().contains("auto-generated") != true
        }
        guard handwritten.isEmpty else {
            throw DepreciationWriteError.handwritten(
                file: url.path,
                ids: handwritten.map(\.id)
            )
        }

        var ids: [EntityKey: Int] = [:]
        for entry in entries {
            guard let id = entry.id,
                  let line = entry.lines.first else {
                continue
            }
            ids[try entities.resolve(line.entity, at: line.location).key] = id
        }
        self.ids = ids
    }
}
