import Foundation

/// The figures `ec` can name, as the reports show them. A name is written in the books, so it never
/// changes meaning; a new meaning gets a new name.
public enum Figure: String, Codable, Sendable, CaseIterable {
    // The result. Costs and withdrawals are positive, as in the report.
    case netTurnover = "net_turnover"
    case costOfRevenue = "cost_of_revenue"
    case grossProfit = "gross_profit"
    case operatingExpenses = "operating_expenses"
    case depreciationExpenses = "depreciation_expenses"
    case financialResult = "financial_result"
    case netProfit = "net_profit"

    case privateContributions = "private_contributions"
    case privateWithdrawals = "private_withdrawals"

    // The balance at the end of the period.
    case assets
    case equity
    case liabilities

    // Tangible and intangible fixed assets.
    case fixedAssetCost = "fixed_asset_cost"
    case fixedAssetInvestments = "fixed_asset_investments"
    case fixedAssetDepreciation = "fixed_asset_depreciation"
    case fixedAssetBookValue = "fixed_asset_book_value"

    // One VAT return, without what was still open from earlier quarters.
    case vatTurnover = "vat_turnover"
    case vatOutput = "vat_output"
    case vatPrivateUse = "vat_private_use"
    case vatDeductible = "vat_deductible"
    /// To pay; negative when there is something to get back.
    case vatDue = "vat_due"

    case kiaInvestments = "kia_investments"
    case kiaDeduction = "kia_deduction"

    /// The periods it exists for.
    public var periods: [FigurePeriod.Kind] {
        switch self {
        case .vatTurnover, .vatOutput, .vatPrivateUse, .vatDeductible, .vatDue: [.quarter]
        case .kiaInvestments, .kiaDeduction: [.year]
        default: FigurePeriod.Kind.allCases
        }
    }

    /// Whether `ec` can also calculate it from the configured assets, apart from what was booked.
    public var isCalculated: Bool {
        switch self {
        case .fixedAssetCost, .fixedAssetInvestments, .fixedAssetDepreciation, .fixedAssetBookValue: true
        default: false
        }
    }

    /// Whether a report divides it over the owners.
    public var hasOwners: Bool {
        switch self {
        case .netProfit, .privateContributions, .privateWithdrawals, .equity, .kiaInvestments, .kiaDeduction: true
        default: false
        }
    }
}

/// `2023`, `2025Q3` or `2023-06`.
public struct FigurePeriod: Hashable, Codable, Sendable, CustomStringConvertible {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case year
        case quarter
        case month
    }

    public let kind: Kind
    public let year: Int
    /// The quarter or the month; 1 for a year.
    public let number: Int

    /// Nil when there is no such period.
    public init?(
        year: Int,
        quarter: Int? = nil,
        month: Int? = nil
    ) {
        guard (1900...2999).contains(year) else { return nil }
        self.year = year

        switch (quarter, month) {
        case (nil, nil):
            (kind, number) = (.year, 1)
        case (let quarter?, nil):
            guard (1...4).contains(quarter) else { return nil }
            (kind, number) = (.quarter, quarter)
        case (nil, let month?):
            guard (1...12).contains(month) else { return nil }
            (kind, number) = (.month, month)
        default:
            return nil
        }
    }

    public init?(
        _ text: String
    ) {
        if let match = text.wholeMatch(of: /([0-9]{4})/) {
            self.init(year: Int(match.1)!)
        } else if let match = text.wholeMatch(of: /([0-9]{4})[Qq]([0-9])/) {
            self.init(year: Int(match.1)!, quarter: Int(match.2)!)
        } else if let match = text.wholeMatch(of: /([0-9]{4})-([0-9]{2})/) {
            self.init(year: Int(match.1)!, month: Int(match.2)!)
        } else {
            return nil
        }
    }

    public var description: String {
        switch kind {
        case .year: "\(year)"
        case .quarter: "\(year)Q\(number)"
        case .month: "\(year)-\(number < 10 ? "0" : "")\(number)"
        }
    }

    /// The period of this kind that `date` is in.
    public init(
        _ kind: Kind,
        containing date: Date,
        calendar: Calendar
    ) {
        let month = calendar.component(.month, from: date)
        self.kind = kind
        self.year = calendar.component(.year, from: date)
        self.number = switch kind {
        case .year: 1
        case .quarter: (month + 2) / 3
        case .month: month
        }
    }

    /// Every period of this kind from the one `date` is in through this one; none when it is later.
    public func since(
        _ date: Date,
        calendar: Calendar
    ) -> [FigurePeriod] {
        let perYear = switch kind {
        case .year: 1
        case .quarter: 4
        case .month: 12
        }
        let first = FigurePeriod(kind, containing: date, calendar: calendar)
        let start = first.year * perYear + first.number - 1
        let end = year * perYear + number - 1
        guard start <= end else { return [] }

        return (start...end).map { index in
            FigurePeriod(kind: kind, year: index / perYear, number: index % perYear + 1)
        }
    }

    private init(kind: Kind, year: Int, number: Int) {
        self.kind = kind
        self.year = year
        self.number = number
    }

    public func window(
        in calendar: Calendar
    ) -> PeriodWindow {
        let month = kind == .quarter ? number * 3 - 2 : number
        let shape: PeriodKind = switch kind {
        case .year: .year
        case .quarter: .quarter
        case .month: .month
        }
        return PeriodSlicer.resolve(
            shape: .init(kind: shape),
            anchor: calendar.date(from: DateComponents(year: year, month: month, day: 1))!,
            calendar: calendar
        ).window
    }
}

/// A `check` in a discrepancy: a figure, what it should agree with, and how far apart they were.
public struct FigureCheck: Codable, Sendable {
    public enum Against: Codable, Sendable, Equatable {
        /// What `ec` calculates from the configured assets.
        case calculation
        /// An amount from outside the books: a return as filed, a bank statement.
        case stated(source: String, amount: Decimal)
    }

    public let figure: Figure
    /// Nil for the whole business.
    public let owner: EntityRef?
    public let period: FigurePeriod
    public let against: Against
    /// The figure minus what it is compared with, when it was written down.
    public let difference: Decimal

    public init(
        figure: Figure,
        owner: EntityRef? = nil,
        period: FigurePeriod,
        against: Against,
        difference: Decimal
    ) {
        self.figure = figure
        self.owner = owner
        self.period = period
        self.against = against
        self.difference = difference
    }
}

/// A check of which the owner exists and is one.
public struct LinkedFigureCheck: Sendable {
    public let figure: Figure
    public let owner: EntityKey?
    public let period: FigurePeriod
    public let against: FigureCheck.Against
    public let difference: Decimal
}
