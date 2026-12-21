import Errors
import Foundation

public struct OwnershipTotalError: SemanticError, ErrorNamespaced, Equatable {
    public let date: Date
    public let total: Decimal
    public let timeZone: TimeZone

    public static let errorNamespace = "accounting.ownership"

    public var errorCode: String {
        "total"
    }

    public var errorPresentation: ErrorPresentation {
        .init(
            message: "The owners together have \(total)% on \(localDateString(date, timeZone: timeZone)), not 100%.",
            recoverySuggestion: "Correct the ownership in config/entities/people/, or its rollforward."
        )
    }
}

public extension EntityStore {
    /// Whether the shares of all owners add up to 100%. They only change on the dates checked here.
    /// Without any ownership there is nothing to add up.
    func validateOwnership(
        timeZone: TimeZone
    ) throws {
        let timelines = byFull.values.compactMap(\.ownership)

        for date in Set(timelines.flatMap(\.dates)).sorted() {
            let total = timelines.map { $0.share(on: date) }.total

            guard total == 100 else {
                throw OwnershipTotalError(date: date, total: total, timeZone: timeZone)
            }
        }
    }
}
