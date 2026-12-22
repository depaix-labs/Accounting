import Accounting
import AccountingCompiler
import Foundation

struct EntryCompilerCommandContext {
    var root: URL
    var settings: EntryCompilerSettings
    var result: EntryCompileDriver.Result

    /// The calendar for everything this command does with dates, in the zone of the settings.
    var calendar: Calendar {
        periodCalendar(
            timeZone: settings.entry.defaultTimezone
        )
    }
}

enum EntryCompilerCommandContextBuilder {
    static func build(
        project: ProjectOptions,
        trace: Bool,
        verbose: Bool = false
    ) async throws -> EntryCompilerCommandContext {
        let provided = URL(
            fileURLWithPath: project.resolvedPath,
            isDirectory: true
        )

        let root = EntryCompilerProject.findRoot(
            startingAt: provided
        ) ?? provided

        let settings = try EntryCompilerSettingsLoader.load(
            from: root,
            trace: trace
        )

        let compileSetting = CompileDriveSetting(
            entities: true,
            accounts: true,
            transactions: true,
            entries: true,
            linking: true,
            loc_trace: trace
        )

        let result = try await EntryCompileDriver.compile(
            projectRoot: root,
            setting: compileSetting,
            verbose: verbose
        )

        EntryPlaceholderCLIReporter.emit(entries: result.entries, verbose: verbose)
        try CompileWarningsReporter.report(result, settings: settings, project: project)

        return EntryCompilerCommandContext(
            root: root,
            settings: settings,
            result: result
        )
    }
}

enum EntryCompilerPeriodResolver {
    static func resolve(
        _ request: EntryCompilerPeriodRequest,
        timeZone: TimeZone
    ) throws -> PeriodRequest {
        try PeriodRequest(
            shape: request.shape,
            anchor: request.anchor,
            from: request.from,
            to: request.to,
            defaultAnchor: Date(),
            timeZone: timeZone
        )
    }
}
