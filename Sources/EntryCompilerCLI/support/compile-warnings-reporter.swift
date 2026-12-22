import Accounting
import AccountingCompiler
import Foundation

/// Shows the warnings of a compile on stderr, or stops when they count as errors.
enum CompileWarningsReporter {
    static func report(
        _ result: EntryCompileDriver.Result,
        settings: EntryCompilerSettings,
        project: ProjectOptions
    ) throws {
        guard !result.warnings.isEmpty else { return }
        if project.warningsAsErrors || settings.checks.warningsAsErrors {
            throw CompileWarningsError(warnings: result.warnings)
        }
        for warning in result.warnings {
            let place = warning.location.map { "\n  In \($0)." } ?? ""
            FileHandle.standardError.write(Data("warning: \(warning.message)\(place)\n".utf8))
        }
    }
}
