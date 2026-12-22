import Accounting
import Errors
import Foundation
import Position

/// Something in books that compile that may still be a mistake.
public struct CompileWarning: Sendable, Equatable {
    public let message: String
    public let location: Position?

    public init(message: String, location: Position?) {
        self.message = message
        self.location = location
    }

    /// Lines of 0, as `checks { zero_amounts = … }` asks.
    static func zeroAmounts(in entries: [LinkedEntry]) -> [CompileWarning] {
        entries.flatMap { entry in
            entry.lines.filter { $0.amount == .zero }.map { line in
                CompileWarning(
                    message: "Entry \(entry.id.map(String.init) ?? "without an id") has a line of 0 on \(line.entity.identifier(displaying: .fullchain)) in \(line.account.code).",
                    location: entry.location
                )
            }
        }
    }
}

/// Warnings that count as errors, by the settings or `--warnings-as-errors`.
public struct CompileWarningsError: SemanticError, ErrorNamespaced {
    public let warnings: [CompileWarning]

    public init(warnings: [CompileWarning]) {
        self.warnings = warnings
    }

    public static let errorNamespace = "accounting.checks"

    public var errorCode: String {
        "warnings"
    }

    public var errorPresentation: ErrorPresentation {
        .init(
            message: warnings.count == 1 ? "A warning counts as an error." : "\(warnings.count) warnings count as errors.",
            reason: warnings.map { warning in
                warning.message + (warning.location.map { " In \($0)." } ?? "")
            }.joined(separator: "\n"),
            recoverySuggestion: "Correct them, or change checks { … } in config/settings.ec."
        )
    }
}
