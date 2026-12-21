import Foundation

public struct RGSNodeSortingCode: Sendable, Codable, Hashable, SortingKeyProviding, Comparable {
    public let segments: [String]

    public var key: String { 
        segments.joined(separator: ".") 
    }

    public init(segments: [String]) {
        self.segments = segments
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    }

    public init(key: String) {
        self.segments = key
        .split(separator: ".", omittingEmptySubsequences: true)
        .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    }

    // extended custom protocol
    @inlinable 
    public var sorteringSegments: [String] { 
        segments 
    }

    // comparable
    @inlinable 
    public static func < (lhs: Self, rhs: Self) -> Bool {
        sorteringLessThan(lhs, rhs)
    }
}

// not yet implemented for now
// designed to replace canonicalKey func in the RGSIndex.build(:)
//
