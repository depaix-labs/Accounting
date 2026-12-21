import Errors
import Foundation

/// How `ec` shows an error: what is wrong, where, and what to do about it.
///
///     error: Expected entity, but found 'entty'.
///       In config/entities/people/owner.ec:1:1.
///       → …
enum CLIErrorOutput {
    static func text(
        _ error: any Error,
        relativeTo folder: String = FileManager.default.currentDirectoryPath
    ) -> String {
        let cause = error.withoutContext
        var lines: [String]

        if let semantic = cause as? any SemanticError {
            let presentation = semantic.errorPresentation
            lines = ["error: \(presentation.message)"]
            lines += (presentation.reason ?? "")
                .split(separator: "\n")
                .map { "  \($0)" }

            if let recovery = presentation.recoverySuggestion {
                lines.append("  → \(recovery)")
            }
        } else {
            let message = (cause as? any LocalizedError)?.errorDescription ?? String(describing: cause)
            lines = ["error: \(message)"]
        }

        lines += error.report(policy: .minimal).contexts.map {
            "  while \($0.message)"
        }

        return lines
            .joined(separator: "\n")
            .replacingOccurrences(of: folder + "/", with: "")
            // The working directory can be spelled /private/var where the project says /var.
            .replacingOccurrences(of: URL(fileURLWithPath: folder).standardizedFileURL.path + "/", with: "")
    }

    static func print(
        _ error: any Error
    ) {
        FileHandle.standardError.write(
            Data((text(error) + "\n").utf8)
        )
    }
}
