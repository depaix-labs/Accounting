import Accounting
import Foundation

/// What became of one written difference, on the books as they are now.
public struct FigureCheckResult: Sendable {
    public enum State: String, Sendable {
        case unchanged
        case smaller
        case larger
        /// The other way round.
        case reversed
        case gone
    }

    public let check: LinkedFigureCheck
    public let figure: Decimal
    public let other: Decimal

    public var difference: Decimal {
        figure - other
    }

    public var state: State {
        let now = difference
        let written = check.difference
        if now == 0 { return .gone }
        if now == written { return .unchanged }
        if (now < 0) != (written < 0) { return .reversed }
        return abs(now) < abs(written) ? .smaller : .larger
    }
}

public struct IssueCheckResult: Sendable {
    public let issue: LinkedIssue
    /// Resolved by a decision, so a difference may stay.
    public let isAccepted: Bool
    public let results: [FigureCheckResult]

    /// An open difference that grew or turned round, or a corrected one that is back.
    public var isProblem: Bool {
        if issue.isOpen {
            return results.contains { $0.state == .larger || $0.state == .reversed }
        }
        return !isAccepted && results.contains { $0.state != .gone }
    }

    /// Open, while nothing is left of any difference.
    public var canBeResolved: Bool {
        issue.isOpen && !results.isEmpty && results.allSatisfy { $0.state == .gone }
    }
}

public enum IssueChecker {
    /// Every issue in order, with each of its checks calculated again.
    public static func run(
        _ result: EntryCompileDriver.Result,
        calendar: Calendar
    ) throws -> [IssueCheckResult] {
        let decisions = Set(result.changes.filter { $0.kind == .decision }.map(\.id))
        var figures = result.issues.contains { !$0.checks.isEmpty }
            ? try Figures(result, calendar: calendar)
            : nil

        return try result.issues.map { issue in
            do {
                return IssueCheckResult(
                    issue: issue,
                    isAccepted: issue.resolvedBy.contains(where: decisions.contains),
                    results: try issue.checks.map { check in
                        let other: Decimal? = switch check.against {
                        case .calculation: try figures?.calculation(of: check.figure, in: check.period)
                        case .stated(_, let amount): amount
                        }
                        let figure = if let owner = check.owner {
                            try figures?.value(check.figure, of: owner, in: check.period)
                        } else {
                            try figures?.value(check.figure, in: check.period)
                        }
                        return FigureCheckResult(
                            check: check,
                            figure: figure ?? 0,
                            other: other ?? 0
                        )
                    }
                )
            } catch {
                throw error.inContext("checking issue \(issue.id)")
            }
        }
    }
}
