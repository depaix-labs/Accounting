import Foundation

public struct EquityOwnerDisplayPlan: Sendable {
    public let sections: [EquityOwnerDisplaySection]

    public init(
        sections: [EquityOwnerDisplaySection]
    ) {
        self.sections = sections
    }
}

public struct EquityOwnerDisplaySection: Sendable {
    public enum Kind: Sendable {
        case manual
        case standard
    }

    public let kind: Kind
    public let rows: [EquityOwnerDisplayRowSpec]

    public init(
        kind: Kind = .manual,
        rows: [EquityOwnerDisplayRowSpec] = []
    ) {
        self.kind = kind
        self.rows = rows
    }
}

public enum EquityOwnerDisplayRowSpec: Sendable {
    case owner(EntityRef)
    case split(EquityOwnerSplitRow)
    case subtotal(EquityOwnerSubtotalRow)
}

public struct EquityOwnerSplitRow: Sendable {
    public let owner: EntityRef
    public let share: Percentage
    public let label: String?
    public let includeInSum: Bool

    public init(
        owner: EntityRef,
        share: Percentage,
        label: String? = nil,
        includeInSum: Bool = true
    ) {
        self.owner = owner
        self.share = share
        self.label = label
        self.includeInSum = includeInSum
    }
}

public struct EquityOwnerSubtotalRow: Sendable {
    public let label: String
    public let members: [EquityOwnerPortion]
    public let includeInSum: Bool

    public init(
        label: String,
        members: [EquityOwnerPortion],
        includeInSum: Bool = true
    ) {
        self.label = label
        self.members = members
        self.includeInSum = includeInSum
    }
}

public struct EquityOwnerPortion: Sendable {
    public let owner: EntityRef
    public let share: Percentage

    public init(
        owner: EntityRef,
        share: Percentage
    ) {
        self.owner = owner
        self.share = share
    }
}

public enum EquityOwnerDisplayStyle: String, Sendable, Codable {
    case normal
    case subtotal
}
