import Foundation

/// A convenience: make a Comparator closure you can pass straight into `sorted(by:)`.
@inlinable
public func makeSortingLessThan() -> (_ a: [String], _ b: [String]) -> Bool {
    return { a, b in compareSortingPaths(a, b) == .orderedAscending }
}
