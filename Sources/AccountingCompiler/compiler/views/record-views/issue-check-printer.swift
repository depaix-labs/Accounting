import Accounting
import Foundation

public enum IssueCheckPrinter {
    /// Open issues, and resolved ones only when their difference is back.
    public static func renderText(
        _ checks: [IssueCheckResult]
    ) -> String {
        let shown = checks.filter { $0.issue.isOpen || $0.isProblem }
        guard !shown.isEmpty else {
            return "No open issues."
        }

        return shown.map { check in
            let state = check.issue.isOpen ? "open" : "resolved by change \(check.issue.resolvedBy.map(String.init).joined(separator: ", ")), but the difference is back"
            var lines = ["\(check.issue.id)  \(check.issue.kind.rawValue) (\(state))"]

            if check.results.isEmpty {
                lines.append("    nothing to calculate")
            }
            for result in check.results {
                let other = switch result.check.against {
                case .calculation: "calculation"
                case .stated(let source, _): source
                }
                let owner = result.check.owner.map { " of \($0.identifier(displaying: .fullchain))" } ?? ""
                lines.append("    \(result.check.figure.rawValue)\(owner) \(result.check.period): \(amount(result.figure)), \(other): \(amount(result.other))")
                lines.append("        difference \(amount(result.difference)), written \(amount(result.check.difference)): \(result.state.rawValue)")
            }
            if check.canBeResolved {
                lines.append("    nothing is left of it: resolve it with a change")
            }
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    /// `-1234.50`, as in the books.
    static func amount(
        _ value: Decimal
    ) -> String {
        value.formatted(
            .number
                .grouping(.never)
                .precision(.fractionLength(2))
                .locale(Locale(identifier: "en_US_POSIX"))
        )
    }
}

public enum FiguresPrinter {
    /// The value of every figure that exists for the period, next to its calculation when it has one.
    public static func renderText(
        _ figures: inout Figures,
        in period: FigurePeriod
    ) throws -> String {
        let width = Figure.allCases.map(\.rawValue.count).max() ?? 0
        var lines = ["\(period)"]

        for figure in Figure.allCases where figure.periods.contains(period.kind) {
            let name = figure.rawValue.padding(toLength: width + 2, withPad: " ", startingAt: 0)
            do {
                var line = name + IssueCheckPrinter.amount(try figures.value(figure, in: period))
                if figure.isCalculated {
                    do {
                        line += "  (calculation \(IssueCheckPrinter.amount(try figures.calculation(of: figure, in: period))))"
                    } catch FigureError.unclassified(let assets) {
                        line += "  (no calculation: without a category \(assets.joined(separator: ", ")))"
                    }
                }
                lines.append(line)
            } catch FigureError.noKIA(let year) {
                lines.append(name + "- (no KIA table for \(year))")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// The figures that are divided over the owners, with the part of each owner who has any.
    public static func renderText(
        _ figures: inout Figures,
        in period: FigurePeriod,
        owners: [EntityKey]
    ) throws -> String {
        let width = Figure.allCases.map(\.rawValue.count).max() ?? 0
        var lines = ["\(period)"]

        for figure in Figure.allCases where figure.hasOwners && figure.periods.contains(period.kind) {
            do {
                lines.append(
                    figure.rawValue.padding(toLength: width + 2, withPad: " ", startingAt: 0)
                        + IssueCheckPrinter.amount(try figures.value(figure, in: period))
                )
                for owner in owners {
                    let amount = try figures.value(figure, of: owner, in: period)
                    guard amount != 0 || owners.count == 1 else { continue }
                    lines.append(
                        "  \(owner.identifier(displaying: .fullchain))  "
                            + IssueCheckPrinter.amount(amount)
                    )
                }
            } catch let error as FigureError {
                lines.append("  - \(error.errorPresentation.message)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
